package com.aarsha.cineaura

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedInputStream
import java.io.File
import java.io.FileInputStream
import java.io.OutputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.URLDecoder
import java.net.URLEncoder
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val DEVICE_CHANNEL = "cineaura/device_controls"
        private const val LOCAL_MEDIA_CHANNEL = "cineaura/local_media"
        private const val NOTIF_CHANNEL = "cineaura/notifications"
        private const val ANDROID_NOTIF_CHANNEL_ID = "cimora_alerts"
        private const val REQ_VIDEO_PERMISSION = 4401
        private const val REQ_PICK_VIDEO = 4402
        private const val REQ_NOTIF_PERMISSION = 4403
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingNotifPermResult: MethodChannel.Result? = null
    private var pendingPickResult: MethodChannel.Result? = null

    private var streamServerSocket: ServerSocket? = null
    private var streamServerPort: Int = 0
    private val streamExecutor = Executors.newCachedThreadPool()
    private val registeredUris = ConcurrentHashMap<String, Uri>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        startSafLoopbackServerIfNeeded()

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DEVICE_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getBrightness" -> {
                    result.success(readCurrentBrightness())
                }
                "setBrightness" -> {
                    val value = (call.argument<Number>("value")?.toDouble() ?: 0.5)
                        .toFloat()
                        .coerceIn(0.01f, 1.0f)
                    runOnUiThread {
                        val lp = window.attributes
                        lp.screenBrightness = value
                        window.attributes = lp
                        result.success(true)
                    }
                }
                "resetBrightness" -> {
                    runOnUiThread {
                        val lp = window.attributes
                        lp.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                        window.attributes = lp
                        result.success(true)
                    }
                }
                "getVolume" -> {
                    val audio = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                    if (audio == null) {
                        result.success(0.8)
                    } else {
                        val cur = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
                        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                        result.success(cur.toDouble() / max.toDouble())
                    }
                }
                "setVolume" -> {
                    val value = (call.argument<Number>("value")?.toDouble() ?: 0.8)
                        .toDouble()
                        .coerceIn(0.0, 1.0)
                    val audio = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                    if (audio != null) {
                        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                        val target = (value * max).toInt().coerceIn(0, max)
                        audio.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
                    }
                    result.success(true)
                }
                "setCutoutMode" -> {
                    val full = call.argument<Boolean>("full") ?: false
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        runOnUiThread {
                            val lp = window.attributes
                            lp.layoutInDisplayCutoutMode = if (full) {
                                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                            } else {
                                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_DEFAULT
                            }
                            window.attributes = lp
                            result.success(true)
                        }
                    } else {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // MX Player / VLC style Local Video MediaStore Channel:
        // Requests READ_MEDIA_VIDEO (Android 13+) / READ_EXTERNAL_STORAGE (Android 12-)
        // ONCE on install and automatically indexes Download, Movies, Telegram, etc.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LOCAL_MEDIA_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> {
                    result.success(hasVideoReadPermission())
                }
                "requestPermission" -> {
                    if (hasVideoReadPermission()) {
                        result.success(true)
                    } else {
                        pendingPermissionResult?.success(false)
                        pendingPermissionResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(requiredVideoPermission()),
                            REQ_VIDEO_PERMISSION
                        )
                    }
                }
                "scanVideos" -> {
                    if (!hasVideoReadPermission()) {
                        result.success(emptyList<Map<String, Any>>())
                        return@setMethodCallHandler
                    }
                    Thread {
                        val videos = scanMediaStoreVideos()
                        runOnUiThread { result.success(videos) }
                    }.start()
                }
                "pickVideoFile" -> {
                    pendingPickResult?.success(null)
                    pendingPickResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "video/*"
                        putExtra(
                            Intent.EXTRA_MIME_TYPES,
                            arrayOf(
                                "video/mp4",
                                "video/x-matroska",
                                "video/webm",
                                "video/quicktime",
                                "video/avi",
                                "video/*"
                            )
                        )
                        addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                        )
                    }
                    try {
                        startActivityForResult(intent, REQ_PICK_VIDEO)
                    } catch (_: Exception) {
                        pendingPickResult = null
                        result.success(null)
                    }
                }
                "resolvePlayableUri" -> {
                    val id = call.argument<String>("id") ?: ""
                    val rawUri = call.argument<String>("contentUri") ?: ""
                    if (id.isNotBlank() && rawUri.isNotBlank()) {
                        try {
                            val parsed = Uri.parse(rawUri)
                            result.success(registerAndBuildLoopbackUrl(id, parsed))
                        } catch (_: Exception) {
                            result.success(null)
                        }
                    } else {
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NOTIF_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> {
                    result.success(hasNotificationPermission())
                }
                "requestPermission" -> {
                    if (hasNotificationPermission()) {
                        result.success(true)
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        pendingNotifPermResult?.success(false)
                        pendingNotifPermResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            REQ_NOTIF_PERMISSION
                        )
                    } else {
                        result.success(true)
                    }
                }
                "showNotification" -> {
                    val id = call.argument<Int>("id") ?: 1001
                    val title = call.argument<String>("title") ?: "Cimora."
                    val body = call.argument<String>("body") ?: ""
                    showSystemNotification(id, title, body)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        try {
            streamServerSocket?.close()
        } catch (_: Exception) {
        }
        streamExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun requiredVideoPermission(): String {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_VIDEO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
    }

    private fun hasVideoReadPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            requiredVideoPermission()
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            return ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        }
        return true
    }

    private fun showSystemNotification(id: Int, title: String, body: String) {
        if (!hasNotificationPermission()) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                ANDROID_NOTIF_CHANNEL_ID,
                "Cimora Releases & Downloads",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Live movie release drops, watchlist reminders, and local downloads"
            }
            nm.createNotificationChannel(channel)
        }
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getActivity(this, id, launchIntent, pendingFlags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, ANDROID_NOTIF_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val notification = builder
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()
        try {
            nm.notify(id, notification)
        } catch (_: Throwable) {
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_VIDEO_PERMISSION) {
            val callback = pendingPermissionResult
            pendingPermissionResult = null
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            callback?.success(granted)
        } else if (requestCode == REQ_NOTIF_PERMISSION) {
            val callback = pendingNotifPermResult
            pendingNotifPermResult = null
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            callback?.success(granted)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_PICK_VIDEO) {
            val callback = pendingPickResult
            pendingPickResult = null
            if (callback == null) return
            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri == null) {
                callback.success(null)
                return
            }
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            } catch (_: Exception) {
            }
            Thread {
                val item = inspectPickedVideoUri(uri)
                runOnUiThread { callback.success(item) }
            }.start()
        }
    }

    private fun scanMediaStoreVideos(): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        }
        val projection = arrayOf(
            MediaStore.Video.Media._ID,
            MediaStore.Video.Media.DISPLAY_NAME,
            MediaStore.Video.Media.BUCKET_DISPLAY_NAME,
            MediaStore.Video.Media.DATA,
            MediaStore.Video.Media.SIZE,
            MediaStore.Video.Media.DURATION,
            MediaStore.Video.Media.WIDTH,
            MediaStore.Video.Media.HEIGHT,
            MediaStore.Video.Media.DATE_MODIFIED
        )
        try {
            contentResolver.query(
                collection,
                projection,
                "${MediaStore.Video.Media.SIZE} > 0",
                null,
                "${MediaStore.Video.Media.DATE_MODIFIED} DESC"
            )?.use { cursor ->
                val idCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media._ID)
                val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DISPLAY_NAME)
                val bucketCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.BUCKET_DISPLAY_NAME)
                val dataCol = cursor.getColumnIndex(MediaStore.Video.Media.DATA)
                val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.SIZE)
                val durCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DURATION)
                val wCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.WIDTH)
                val hCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.HEIGHT)
                val modCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATE_MODIFIED)

                while (cursor.moveToNext()) {
                    val mediaId = cursor.getLong(idCol)
                    val fileName = cursor.getString(nameCol) ?: "Video.mp4"
                    val bucketRaw = cursor.getString(bucketCol)?.trim().orEmpty()
                    val folderLabel = if (bucketRaw.isNotEmpty()) bucketRaw else "Download"
                    val filePath = if (dataCol >= 0) cursor.getString(dataCol) ?: "" else ""
                    val sizeBytes = cursor.getLong(sizeCol)
                    val durationMs = cursor.getLong(durCol)
                    val width = cursor.getInt(wCol)
                    val height = cursor.getInt(hCol)
                    val modSec = cursor.getLong(modCol)

                    val contentUri = ContentUris.withAppendedId(
                        MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                        mediaId
                    )
                    val itemId = "local_$mediaId"
                    val playUri = if (filePath.isNotEmpty() && File(filePath).canRead()) {
                        Uri.fromFile(File(filePath)).toString()
                    } else {
                        registerAndBuildLoopbackUrl(itemId, contentUri)
                    }

                    list.add(
                        mapOf(
                            "id" to itemId,
                            "fileName" to fileName,
                            "folder" to folderLabel,
                            "contentUri" to contentUri.toString(),
                            "playUri" to playUri,
                            "sizeBytes" to sizeBytes,
                            "durationMs" to durationMs,
                            "width" to width,
                            "height" to height,
                            "dateModifiedSec" to modSec
                        )
                    )
                    if (list.size >= 300) break
                }
            }
        } catch (_: Exception) {
        }
        return list
    }

    private fun inspectPickedVideoUri(uri: Uri): Map<String, Any>? {
        var displayName = "Movie.mp4"
        var sizeBytes = 0L
        try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    val sIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (nIdx >= 0) displayName = cursor.getString(nIdx) ?: displayName
                    if (sIdx >= 0) sizeBytes = cursor.getLong(sIdx)
                }
            }
        } catch (_: Exception) {
        }

        var durationMs = 0L
        var width = 0
        var height = 0
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(this, uri)
            durationMs = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_DURATION
            )?.toLongOrNull() ?: 0L
            width = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH
            )?.toIntOrNull() ?: 0
            height = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT
            )?.toIntOrNull() ?: 0
        } catch (_: Exception) {
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }

        val itemId = "local_pick_${uri.toString().hashCode().toUInt()}"
        val playUri = registerAndBuildLoopbackUrl(itemId, uri)
        return mapOf(
            "id" to itemId,
            "fileName" to displayName,
            "folder" to "Picked",
            "contentUri" to uri.toString(),
            "playUri" to playUri,
            "sizeBytes" to sizeBytes,
            "durationMs" to durationMs,
            "width" to width,
            "height" to height,
            "dateModifiedSec" to (System.currentTimeMillis() / 1000L)
        )
    }

    private fun startSafLoopbackServerIfNeeded() {
        if (streamServerSocket != null && streamServerPort > 0) return
        try {
            val socket = ServerSocket(0, 16, InetAddress.getByName("127.0.0.1"))
            streamServerSocket = socket
            streamServerPort = socket.localPort
            val acceptThread = Thread {
                while (!socket.isClosed) {
                    try {
                        val client = socket.accept()
                        streamExecutor.execute { handleSafStreamClient(client) }
                    } catch (_: Exception) {
                        if (socket.isClosed) break
                    }
                }
            }
            acceptThread.isDaemon = true
            acceptThread.start()
        } catch (_: Exception) {
        }
    }

    private fun registerAndBuildLoopbackUrl(id: String, uri: Uri): String {
        startSafLoopbackServerIfNeeded()
        registeredUris[id] = uri
        val encoded = URLEncoder.encode(id, "UTF-8")
        return "http://127.0.0.1:$streamServerPort/video/$encoded"
    }

    private fun handleSafStreamClient(client: Socket) {
        client.use { sock ->
            try {
                val input = BufferedInputStream(sock.getInputStream())
                val headerBytes = ArrayList<Byte>(512)
                var prev3 = 0
                var prev2 = 0
                var prev1 = 0
                while (true) {
                    val b = input.read()
                    if (b == -1) break
                    headerBytes.add(b.toByte())
                    if (prev3 == '\r'.code && prev2 == '\n'.code && prev1 == '\r'.code && b == '\n'.code) {
                        break
                    }
                    prev3 = prev2
                    prev2 = prev1
                    prev1 = b
                    if (headerBytes.size > 16384) return
                }
                val headerText = String(headerBytes.toByteArray(), Charsets.UTF_8)
                val lines = headerText.split("\r\n")
                if (lines.isEmpty()) return
                val requestParts = lines[0].split(" ")
                if (requestParts.size < 2) return
                val method = requestParts[0].uppercase(Locale.US)
                val rawPath = requestParts[1].substringBefore("?")
                val id = URLDecoder.decode(rawPath.removePrefix("/video/"), "UTF-8")
                val targetUri = registeredUris[id] ?: return

                var rangeHeader: String? = null
                for (line in lines.drop(1)) {
                    if (line.lowercase(Locale.US).startsWith("range:")) {
                        rangeHeader = line.substringAfter(":").trim()
                    }
                }

                val out = sock.getOutputStream()
                val pfd = contentResolver.openFileDescriptor(targetUri, "r")
                if (pfd == null) {
                    writeHttpError(out, 404, "Not Found")
                    return
                }
                pfd.use { fd ->
                    val totalSize = fd.statSize
                    if (totalSize <= 0L) {
                        writeHttpError(out, 500, "Unknown Size")
                        return
                    }
                    var start = 0L
                    var end = totalSize - 1L
                    var isPartial = false
                    if (rangeHeader != null && rangeHeader.startsWith("bytes=")) {
                        isPartial = true
                        val spec = rangeHeader.removePrefix("bytes=").substringBefore(",")
                        val sStr = spec.substringBefore("-")
                        val eStr = spec.substringAfter("-", "")
                        start = sStr.toLongOrNull() ?: 0L
                        end = if (eStr.isNotBlank()) eStr.toLongOrNull() ?: (totalSize - 1L) else totalSize - 1L
                        start = start.coerceIn(0L, totalSize - 1L)
                        end = end.coerceIn(start, totalSize - 1L)
                    }
                    val contentLen = (end - start) + 1L
                    val resp = StringBuilder()
                    if (isPartial) {
                        resp.append("HTTP/1.1 206 Partial Content\r\n")
                        resp.append("Content-Range: bytes $start-$end/$totalSize\r\n")
                    } else {
                        resp.append("HTTP/1.1 200 OK\r\n")
                    }
                    resp.append("Accept-Ranges: bytes\r\n")
                    resp.append("Content-Type: video/mp4\r\n")
                    resp.append("Content-Length: $contentLen\r\n")
                    resp.append("Connection: close\r\n\r\n")
                    out.write(resp.toString().toByteArray(Charsets.UTF_8))

                    if (method == "HEAD") {
                        out.flush()
                        return
                    }

                    FileInputStream(fd.fileDescriptor).use { fis ->
                        fis.channel.position(start)
                        val buf = ByteArray(64 * 1024)
                        var remaining = contentLen
                        while (remaining > 0L) {
                            val toRead = minOf(buf.size.toLong(), remaining).toInt()
                            val n = fis.read(buf, 0, toRead)
                            if (n <= 0) break
                            out.write(buf, 0, n)
                            remaining -= n
                        }
                        out.flush()
                    }
                }
            } catch (_: Exception) {
            }
        }
    }

    private fun writeHttpError(out: OutputStream, code: Int, msg: String) {
        try {
            out.write("HTTP/1.1 $code $msg\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".toByteArray())
            out.flush()
        } catch (_: Exception) {
        }
    }

    private fun readCurrentBrightness(): Double {
        val overrideVal = window.attributes.screenBrightness
        if (overrideVal >= 0f) {
            return overrideVal.toDouble().coerceIn(0.01, 1.0)
        }
        try {
            val floatBright = Settings.System.getFloat(
                contentResolver,
                "screen_brightness_float",
                -1f
            )
            if (floatBright in 0f..1f) {
                return floatBright.toDouble().coerceIn(0.01, 1.0)
            }
        } catch (_: Exception) {
        }

        return try {
            val raw = Settings.System.getInt(
                contentResolver,
                Settings.System.SCREEN_BRIGHTNESS,
                128
            )
            val maxGuess = when {
                raw <= 255 -> 255.0
                raw <= 1023 -> 1023.0
                raw <= 2047 -> 2047.0
                else -> 4095.0
            }
            (raw.toDouble() / maxGuess).coerceIn(0.01, 1.0)
        } catch (_: Exception) {
            0.5
        }
    }
}
