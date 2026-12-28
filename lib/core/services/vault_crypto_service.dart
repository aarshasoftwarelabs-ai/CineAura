import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

/// Manages per-file AES-256-CTR encryption in app-private storage and streams
/// decrypted byte ranges on-the-fly over a local loopback HTTP proxy so plaintext
/// video never touches disk.
class VaultCryptoService {
  VaultCryptoService._();
  static final VaultCryptoService instance = VaultCryptoService._();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(),
  );

  final Map<String, ({String path, String keyB64, String ivB64})>
      _registeredMedia = {};
  HttpServer? _proxyServer;
  int? _port;
  String? _sessionToken;

  Future<Directory> getVaultDirectory() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}cineaura_vault');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Generates and securely stores an AES-256 key + 128-bit IV for [itemId].
  Future<({Uint8List key, Uint8List iv})> createOrLoadKeyPair(
    String itemId,
  ) async {
    final stored = await _storage.read(key: 'vault_key_$itemId');
    if (stored != null) {
      final map = jsonDecode(stored) as Map<String, dynamic>;
      return (
        key: base64Decode(map['k'] as String),
        iv: base64Decode(map['iv'] as String),
      );
    }

    final rng = Random.secure();
    final key = Uint8List.fromList(List.generate(32, (_) => rng.nextInt(256)));
    final iv = Uint8List.fromList(List.generate(16, (_) => rng.nextInt(256)));
    await _storage.write(
      key: 'vault_key_$itemId',
      value: jsonEncode({'k': base64Encode(key), 'iv': base64Encode(iv)}),
    );
    return (key: key, iv: iv);
  }

  Future<void> deleteKeyPair(String itemId) async {
    await _storage.delete(key: 'vault_key_$itemId');
    _registeredMedia.remove(itemId);
  }

  /// Transforms [chunk] in-place using AES-256-CTR starting at byte [fileOffset].
  /// Encryption and decryption are identical operations in CTR mode.
  Uint8List transformCtrBytes({
    required Uint8List chunk,
    required int fileOffset,
    required Uint8List keyBytes,
    required Uint8List baseIv,
  }) {
    final aes = enc.AES(enc.Key(keyBytes), mode: enc.AESMode.ecb, padding: null);
    final out = Uint8List(chunk.length);

    var currentBlock = fileOffset ~/ 16;
    var intraBlockOffset = fileOffset % 16;
    var i = 0;

    while (i < chunk.length) {
      final counter = _counterForBlock(baseIv, currentBlock);
      final keystream = aes.encrypt(counter).bytes;

      while (intraBlockOffset < 16 && i < chunk.length) {
        out[i] = chunk[i] ^ keystream[intraBlockOffset];
        i++;
        intraBlockOffset++;
      }
      currentBlock++;
      intraBlockOffset = 0;
    }
    return out;
  }

  Uint8List _counterForBlock(Uint8List baseIv, int blockIndex) {
    final out = Uint8List.fromList(baseIv);
    var carry = blockIndex;
    for (var pos = 15; pos >= 0 && carry > 0; pos--) {
      final sum = out[pos] + (carry & 0xFF);
      out[pos] = sum & 0xFF;
      carry = (carry >> 8) + (sum >> 8);
    }
    return out;
  }

  /// Starts the local loopback HTTP range server if needed and returns a
  /// playback URI usable directly by ExoPlayer / VideoPlayerController.
  Future<Uri> getPlaybackUri({
    required String itemId,
    required String encryptedFilePath,
  }) async {
    final kp = await createOrLoadKeyPair(itemId);
    _registeredMedia[itemId] = (
      path: encryptedFilePath,
      keyB64: base64Encode(kp.key),
      ivB64: base64Encode(kp.iv),
    );
    await _ensureProxyStarted();
    return Uri.parse(
      'http://127.0.0.1:$_port/stream/$itemId.mp4?token=$_sessionToken',
    );
  }

  Future<void> _ensureProxyStarted() async {
    if (_proxyServer != null && _port != null) return;
    final rng = Random.secure();
    _sessionToken = base64UrlEncode(List.generate(18, (_) => rng.nextInt(256)));
    _proxyServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _port = _proxyServer!.port;
    _proxyServer!.listen(_handleRequest);
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      final token = request.uri.queryParameters['token'];
      if (token != _sessionToken) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }

      final segment = request.uri.pathSegments.last;
      final itemId = segment.replaceAll('.mp4', '');
      final entry = _registeredMedia[itemId];
      if (entry == null) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }

      final file = File(entry.path);
      if (!await file.exists()) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }

      final totalLength = await file.length();
      final keyBytes = base64Decode(entry.keyB64);
      final ivBytes = base64Decode(entry.ivB64);

      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      var start = 0;
      var end = totalLength - 1;

      if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
        final spec = rangeHeader.substring(6).split('-');
        if (spec[0].isNotEmpty) {
          start = int.tryParse(spec[0]) ?? 0;
        }
        if (spec.length > 1 && spec[1].isNotEmpty) {
          end = int.tryParse(spec[1]) ?? (totalLength - 1);
        }
        end = end.clamp(start, totalLength - 1);
        request.response.statusCode = HttpStatus.partialContent;
        request.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/$totalLength',
        );
      } else {
        request.response.statusCode = HttpStatus.ok;
      }

      final contentLength = end - start + 1;
      request.response.headers.set(HttpHeaders.contentTypeHeader, 'video/mp4');
      request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      request.response.headers.contentLength = contentLength;

      if (request.method == 'HEAD') {
        await request.response.close();
        return;
      }

      final raf = await file.open();
      try {
        await raf.setPosition(start);
        var remaining = contentLength;
        var offset = start;
        const chunkSize = 64 * 1024;
        while (remaining > 0) {
          final toRead = remaining < chunkSize ? remaining : chunkSize;
          final encrypted = await raf.read(toRead);
          if (encrypted.isEmpty) break;
          final decrypted = transformCtrBytes(
            chunk: encrypted,
            fileOffset: offset,
            keyBytes: keyBytes,
            baseIv: ivBytes,
          );
          request.response.add(decrypted);
          offset += encrypted.length;
          remaining -= encrypted.length;
        }
      } finally {
        await raf.close();
      }
      await request.response.close();
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }
}
