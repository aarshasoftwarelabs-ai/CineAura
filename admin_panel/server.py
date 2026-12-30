import base64
import concurrent.futures
import datetime
import hashlib
import hmac
import http.client
import json
import os
import re
import shutil
import socket
import ssl
import subprocess
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HTML_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "index.html")
PORT = int(os.environ.get("PORT") or os.environ.get("CINEAURA_ADMIN_PORT", "8787"))
HOST = os.environ.get("HOST") or ("0.0.0.0" if os.environ.get("PORT") else "127.0.0.1")

_DOH_IP_CACHE = None
_SESSION_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".session.json")
_R2_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".r2.json")
_R2_UPLOAD_PROGRESS = {}
_AUTH_SESSION = {"access_token": None, "refresh_token": None, "email": None}


def _load_auth_session():
    if os.path.isfile(_SESSION_FILE):
        try:
            with open(_SESSION_FILE, "r", encoding="utf-8") as f:
                saved = json.load(f)
                if isinstance(saved, dict):
                    _AUTH_SESSION["access_token"] = saved.get("access_token")
                    _AUTH_SESSION["refresh_token"] = saved.get("refresh_token")
                    _AUTH_SESSION["email"] = saved.get("email")
        except Exception:
            pass


def _save_auth_session():
    try:
        with open(_SESSION_FILE, "w", encoding="utf-8") as f:
            json.dump(_AUTH_SESSION, f)
    except Exception:
        pass


_load_auth_session()
_VIDEO_EXTS = (".mp4", ".mkv", ".mov", ".webm", ".m4v")


def _default_media_dir():
    return os.path.join(os.path.expanduser("~"), "Videos")


_LOCAL_MEDIA_STATE = {
    "dir": _default_media_dir(),
    "tunnel_url": "",
}
_TUNNEL_PROC = None
_TUNNEL_LOCK = threading.Lock()


def find_cloudflared_exe():
    direct = shutil.which("cloudflared")
    if direct:
        return direct
    for cand in (
        os.path.join(os.environ.get("ProgramFiles", r"C:\Program Files"), "cloudflared", "cloudflared.exe"),
        os.path.join(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)"), "cloudflared", "cloudflared.exe"),
        os.path.join(os.environ.get("LOCALAPPDATA", ""), "Microsoft", "WinGet", "Links", "cloudflared.exe"),
    ):
        if cand and os.path.isfile(cand):
            return cand
    return None


def _drain_proc_async(proc):
    def _drain():
        try:
            if proc.stdout:
                for _ in proc.stdout:
                    pass
        except Exception:
            pass
    threading.Thread(target=_drain, daemon=True).start()


def start_free_tunnel():
    global _TUNNEL_PROC
    with _TUNNEL_LOCK:
        if _TUNNEL_PROC and _TUNNEL_PROC.poll() is None and _LOCAL_MEDIA_STATE.get("tunnel_url"):
            return True, _LOCAL_MEDIA_STATE["tunnel_url"]
        if _TUNNEL_PROC and _TUNNEL_PROC.poll() is None:
            try:
                _TUNNEL_PROC.terminate()
            except Exception:
                pass

        # Primary: instant zero-lag localhost.run SSH TLS tunnel (works reliably across Jio/Indian ISPs).
        ssh_exe = shutil.which("ssh")
        if ssh_exe:
            proc = subprocess.Popen(
                [
                    ssh_exe,
                    "-T",
                    "-o", "StrictHostKeyChecking=no",
                    "-o", "ServerAliveInterval=30",
                    "-o", "ConnectTimeout=8",
                    "-R", f"80:127.0.0.1:{PORT}",
                    "nokey@localhost.run",
                ],
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                encoding="utf-8",
                errors="replace",
            )
            found_url = None
            deadline = time.time() + 15.0
            while time.time() < deadline and proc.poll() is None:
                line = proc.stdout.readline()
                if not line:
                    continue
                m = re.search(r"https://[a-z0-9.-]+\.lhr\.life", line, re.IGNORECASE)
                if m:
                    cand = m.group(0).rstrip("/")
                    try:
                        with urllib.request.urlopen(f"{cand}/health", timeout=6) as r:
                            if r.status < 400:
                                found_url = cand
                                break
                    except Exception:
                        pass
            if found_url:
                _TUNNEL_PROC = proc
                _LOCAL_MEDIA_STATE["tunnel_url"] = found_url
                _drain_proc_async(proc)
                return True, found_url
            try:
                proc.terminate()
            except Exception:
                pass

        # Fallback: Cloudflare quick tunnel over HTTP/2 IPv4.
        exe = find_cloudflared_exe()
        if not exe:
            return False, "Neither OpenSSH nor cloudflared was available to create a tunnel"
        proc = subprocess.Popen(
            [exe, "tunnel", "--protocol", "http2", "--edge-ip-version", "4", "--url", f"http://127.0.0.1:{PORT}", "--no-autoupdate"],
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        found_url = None
        registered = False
        deadline = time.time() + 20.0
        while time.time() < deadline and proc.poll() is None:
            line = proc.stdout.readline()
            if not line:
                continue
            m = re.search(r"https://[a-z0-9.-]+\.trycloudflare\.com", line, re.IGNORECASE)
            if m:
                found_url = m.group(0).rstrip("/")
            if "Registered tunnel connection" in line:
                registered = True
            if found_url and registered:
                break
        if found_url and registered:
            _TUNNEL_PROC = proc
            _LOCAL_MEDIA_STATE["tunnel_url"] = found_url
            _drain_proc_async(proc)
            return True, found_url
        try:
            proc.terminate()
        except Exception:
            pass
        return False, "Tunnel did not connect in time. Paste a Cloudflare R2 URL instead!"

ENV_KEYS = (
    "TMDB_API_KEY",
    "TMDB_READ_TOKEN",
    "SUPABASE_URL",
    "SUPABASE_ANON_KEY",
    "GCORE_API_KEY",
    "R2_PUBLIC_BASE_URL",
    "R2_ENDPOINT",
    "R2_BUCKET",
    "R2_ACCESS_KEY_ID",
    "R2_SECRET_ACCESS_KEY",
    "R2_REGION",
    "ADMIN_PANEL_PASSWORD",
)


def _load_r2_config():
    if os.path.isfile(_R2_FILE):
        try:
            with open(_R2_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
                if isinstance(data, dict):
                    return data
        except Exception:
            pass
    return {}


def _save_r2_config(cfg):
    try:
        with open(_R2_FILE, "w", encoding="utf-8") as f:
            json.dump(cfg, f, indent=2)
        return True
    except Exception:
        return False


def load_env():
    file_env = {}
    for candidate in (
        os.path.join(ROOT_DIR, "assets", "env.json"),
        os.path.join(ROOT_DIR, "env.json"),
    ):
        if os.path.exists(candidate):
            try:
                with open(candidate, "r", encoding="utf-8") as f:
                    loaded = json.load(f)
                    if isinstance(loaded, dict):
                        file_env = loaded
                        break
            except Exception:
                pass

    merged = dict(file_env)
    r2_cfg = _load_r2_config()
    for k in ENV_KEYS:
        val = (r2_cfg.get(k) or "").strip() if isinstance(r2_cfg.get(k), str) else ""
        if val:
            merged[k] = val
    for k in ENV_KEYS:
        val = (os.environ.get(k) or "").strip()
        if val:
            merged[k] = val
    return merged


def _normalize_r2_endpoint(endpoint, bucket=""):
    ep = (endpoint or "").strip().rstrip("/")
    if not ep:
        return ""
    if not ep.startswith(("http://", "https://")):
        ep = "https://" + ep
    parsed = urllib.parse.urlparse(ep)
    path = parsed.path.rstrip("/")
    if bucket and path.endswith("/" + bucket):
        path = path[: -(len(bucket) + 1)]
    return urllib.parse.urlunparse((parsed.scheme, parsed.netloc, path.rstrip("/"), "", "", ""))


def _r2_region_from_endpoint(endpoint, explicit=""):
    reg = (explicit or "").strip()
    if reg:
        return reg
    host = urllib.parse.urlparse(endpoint or "").netloc.lower()
    m = re.match(r"^s3\.([a-z0-9-]+)\.backblazeb2\.com$", host)
    if m:
        return m.group(1)
    return "auto"


def _aws_uri_encode(val, encode_slash=True):
    safe = "-_.~" if encode_slash else "-_.~/"
    return urllib.parse.quote(val, safe=safe)


def _sigv4_sign_key(secret_key, date_stamp, region, service="s3"):
    def _h(key, msg):
        return hmac.new(key, msg.encode("utf-8"), hashlib.sha256).digest()

    k_date = _h(("AWS4" + secret_key).encode("utf-8"), date_stamp)
    k_region = _h(k_date, region)
    k_service = _h(k_region, service)
    return _h(k_service, "aws4_request")


def _s3_ipv4_request(method, endpoint, path_and_qs, headers, body_bytes=b"", timeout=30, retries=3):
    parsed = urllib.parse.urlparse(endpoint)
    host_header = parsed.netloc
    host_only = parsed.hostname or host_header
    is_https = parsed.scheme != "http"
    port = parsed.port or (443 if is_https else 80)

    ips = []
    try:
        for info in socket.getaddrinfo(host_only, port, socket.AF_INET, socket.SOCK_STREAM):
            ip = info[4][0]
            if ip not in ips:
                ips.append(ip)
    except Exception:
        pass
    if not ips:
        ips = [host_only]

    last_err = None
    for attempt in range(max(1, retries)):
        target_ip = ips[attempt % len(ips)]
        conn = None
        try:
            raw_sock = socket.create_connection((target_ip, port), timeout=timeout)
            if is_https:
                ctx = ssl.create_default_context()
                sock = ctx.wrap_socket(raw_sock, server_hostname=host_only)
                conn = http.client.HTTPSConnection(host_header, port, timeout=timeout)
            else:
                sock = raw_sock
                conn = http.client.HTTPConnection(host_header, port, timeout=timeout)
            conn.sock = sock
            req_headers = {
                "User-Agent": "CineAuraStudio/1.0",
                "Connection": "close",
                **headers,
            }
            if body_bytes:
                req_headers["Content-Length"] = str(len(body_bytes))
            elif method in ("PUT", "POST"):
                req_headers["Content-Length"] = "0"
            conn.request(method, path_and_qs, body=body_bytes if body_bytes else None, headers=req_headers)
            resp = conn.getresponse()
            resp_data = resp.read()
            resp_headers = {k.lower(): v for k, v in resp.getheaders()}
            return resp.status, resp_headers, resp_data
        except Exception as e:
            last_err = e
            time.sleep(0.35 * (attempt + 1))
        finally:
            if conn:
                try:
                    conn.close()
                except Exception:
                    pass
    raise RuntimeError(str(last_err) or type(last_err).__name__)


def _s3_sign_v4(
    method,
    endpoint,
    bucket,
    object_key="",
    query_pairs=None,
    extra_headers=None,
    payload_hash=None,
    access_key="",
    secret_key="",
    region="auto",
):
    ep = _normalize_r2_endpoint(endpoint, bucket)
    parsed = urllib.parse.urlparse(ep)
    if not parsed.netloc or not bucket:
        raise ValueError("Invalid R2/B2 Endpoint or Bucket name")

    if payload_hash is None:
        payload_hash = hashlib.sha256(b"").hexdigest()
    now = datetime.datetime.now(datetime.timezone.utc)
    amz_date = now.strftime("%Y%m%dT%H%M%SZ")
    date_stamp = now.strftime("%Y%m%d")

    base_path = parsed.path.rstrip("/")
    clean_key = (object_key or "").lstrip("/")
    raw_uri = f"{base_path}/{bucket}/{clean_key}" if clean_key else f"{base_path}/{bucket}"
    canonical_uri = _aws_uri_encode(raw_uri, encode_slash=False)

    qp = sorted(query_pairs or [])
    canonical_qs = "&".join(f"{_aws_uri_encode(k)}={_aws_uri_encode(v)}" for k, v in qp)
    req_qs = "&".join(
        (_aws_uri_encode(k) if v == "" else f"{_aws_uri_encode(k)}={_aws_uri_encode(v)}")
        for k, v in qp
    )
    req_path = f"{canonical_uri}?{req_qs}" if req_qs else canonical_uri

    hdrs = {
        "host": parsed.netloc,
        "x-amz-content-sha256": payload_hash,
        "x-amz-date": amz_date,
    }
    for k, v in (extra_headers or {}).items():
        hdrs[k.lower()] = str(v)

    sorted_hdr_keys = sorted(hdrs.keys())
    canonical_headers = "".join(f"{k}:{hdrs[k]}\n" for k in sorted_hdr_keys)
    signed_headers = ";".join(sorted_hdr_keys)
    canonical_req = (
        f"{method}\n{canonical_uri}\n{canonical_qs}\n"
        f"{canonical_headers}\n{signed_headers}\n{payload_hash}"
    )
    scope = f"{date_stamp}/{region}/s3/aws4_request"
    string_to_sign = (
        f"AWS4-HMAC-SHA256\n{amz_date}\n{scope}\n"
        f"{hashlib.sha256(canonical_req.encode('utf-8')).hexdigest()}"
    )
    sig_key = _sigv4_sign_key(secret_key, date_stamp, region, "s3")
    signature = hmac.new(sig_key, string_to_sign.encode("utf-8"), hashlib.sha256).hexdigest()
    auth_header = (
        f"AWS4-HMAC-SHA256 Credential={access_key}/{scope}, "
        f"SignedHeaders={signed_headers}, Signature={signature}"
    )
    out_headers = dict(hdrs)
    out_headers["Authorization"] = auth_header
    out_headers.pop("host", None)
    return ep, req_path, out_headers


def _s3_list_objects(endpoint, bucket, access_key, secret_key, region="auto", public_base_url=""):
    ep, req_path, hdrs = _s3_sign_v4(
        "GET",
        endpoint,
        bucket,
        query_pairs=[("list-type", "2"), ("max-keys", "500")],
        access_key=access_key,
        secret_key=secret_key,
        region=region,
    )
    status, _, xml_bytes = _s3_ipv4_request("GET", ep, req_path, hdrs, timeout=20, retries=3)
    if status >= 400:
        raise RuntimeError(f"Bucket HTTP {status}: {xml_bytes.decode('utf-8', errors='replace')[:240]}")

    root = ET.fromstring(xml_bytes)
    pub_base = (public_base_url or "").strip().rstrip("/")
    allowed_exts = set(_VIDEO_EXTS) | {".m3u8"}
    items = []
    for elem in root.iter():
        if elem.tag.split("}")[-1] != "Contents":
            continue
        key = ""
        size = 0
        last_mod = ""
        for child in elem:
            tag = child.tag.split("}")[-1]
            if tag == "Key" and child.text:
                key = child.text
            elif tag == "Size" and child.text:
                try:
                    size = int(child.text)
                except ValueError:
                    size = 0
            elif tag == "LastModified" and child.text:
                last_mod = child.text
        if not key or key.endswith("/"):
            continue
        if os.path.splitext(key)[1].lower() not in allowed_exts:
            continue
        encoded_key = _aws_uri_encode(key, encode_slash=False).lstrip("/")
        file_url = f"{pub_base}/{encoded_key}" if pub_base else ""
        items.append(
            {
                "key": key,
                "name": os.path.basename(key),
                "sizeMb": round(size / (1024 * 1024)),
                "lastModified": last_mod,
                "url": file_url,
            }
        )
    items.sort(key=lambda x: x.get("lastModified") or "", reverse=True)
    return items


def _s3_presign_put(endpoint, bucket, object_key, access_key, secret_key, region="auto", expires=3600, public_base_url=""):
    ep = _normalize_r2_endpoint(endpoint, bucket)
    parsed = urllib.parse.urlparse(ep)
    if not parsed.netloc or not bucket or not object_key:
        raise ValueError("Invalid endpoint, bucket, or object key")

    clean_key = object_key.lstrip("/")
    now = datetime.datetime.now(datetime.timezone.utc)
    amz_date = now.strftime("%Y%m%dT%H%M%SZ")
    date_stamp = now.strftime("%Y%m%d")
    scope = f"{date_stamp}/{region}/s3/aws4_request"

    base_path = parsed.path.rstrip("/")
    canonical_uri = _aws_uri_encode(f"{base_path}/{bucket}/{clean_key}", encode_slash=False)
    query_params = sorted(
        [
            ("X-Amz-Algorithm", "AWS4-HMAC-SHA256"),
            ("X-Amz-Credential", f"{access_key}/{scope}"),
            ("X-Amz-Date", amz_date),
            ("X-Amz-Expires", str(expires)),
            ("X-Amz-SignedHeaders", "host"),
        ]
    )
    canonical_qs = "&".join(f"{_aws_uri_encode(k)}={_aws_uri_encode(v)}" for k, v in query_params)
    canonical_headers = f"host:{parsed.netloc}\n"
    canonical_req = (
        f"PUT\n{canonical_uri}\n{canonical_qs}\n"
        f"{canonical_headers}\nhost\nUNSIGNED-PAYLOAD"
    )
    string_to_sign = (
        f"AWS4-HMAC-SHA256\n{amz_date}\n{scope}\n"
        f"{hashlib.sha256(canonical_req.encode('utf-8')).hexdigest()}"
    )
    sig_key = _sigv4_sign_key(secret_key, date_stamp, region, "s3")
    signature = hmac.new(sig_key, string_to_sign.encode("utf-8"), hashlib.sha256).hexdigest()

    upload_url = f"{ep}/{_aws_uri_encode(bucket)}/{_aws_uri_encode(clean_key, encode_slash=False)}?{canonical_qs}&X-Amz-Signature={signature}"
    pub_base = (public_base_url or "").strip().rstrip("/")
    public_url = f"{pub_base}/{_aws_uri_encode(clean_key, encode_slash=False)}" if pub_base else ""
    return upload_url, clean_key, public_url


def _s3_put_cors(endpoint, bucket, access_key, secret_key, region="auto"):
    cors_xml = (
        b'<CORSConfiguration><CORSRule>'
        b'<AllowedOrigin>*</AllowedOrigin>'
        b'<AllowedMethod>GET</AllowedMethod>'
        b'<AllowedMethod>HEAD</AllowedMethod>'
        b'<AllowedMethod>PUT</AllowedMethod>'
        b'<AllowedHeader>*</AllowedHeader>'
        b'<ExposeHeader>ETag</ExposeHeader>'
        b'<MaxAgeSeconds>86400</MaxAgeSeconds>'
        b'</CORSRule></CORSConfiguration>'
    )
    content_md5 = base64.b64encode(hashlib.md5(cors_xml).digest()).decode("ascii")
    payload_hash = hashlib.sha256(cors_xml).hexdigest()
    try:
        ep, req_path, hdrs = _s3_sign_v4(
            "PUT",
            endpoint,
            bucket,
            query_pairs=[("cors", "")],
            extra_headers={"content-md5": content_md5, "content-type": "application/xml"},
            payload_hash=payload_hash,
            access_key=access_key,
            secret_key=secret_key,
            region=region,
        )
        status, _, resp_body = _s3_ipv4_request("PUT", ep, req_path, hdrs, body_bytes=cors_xml, timeout=15, retries=3)
        if status < 300:
            return True, "CORS enabled on bucket"
        return False, f"HTTP {status}: {resp_body.decode('utf-8', errors='replace')[:120]}"
    except Exception as e:
        return False, str(e) or type(e).__name__


def _s3_multipart_start(endpoint, bucket, object_key, content_type, access_key, secret_key, region="auto", public_base_url=""):
    clean_key = object_key.lstrip("/")
    ep, req_path, hdrs = _s3_sign_v4(
        "POST",
        endpoint,
        bucket,
        object_key=clean_key,
        query_pairs=[("uploads", "")],
        extra_headers={"content-type": content_type or "application/octet-stream"},
        access_key=access_key,
        secret_key=secret_key,
        region=region,
    )
    status, _, body_bytes = _s3_ipv4_request("POST", ep, req_path, hdrs, timeout=20, retries=3)
    if status >= 400:
        raise RuntimeError(f"Start multipart HTTP {status}: {body_bytes.decode('utf-8', errors='replace')[:200]}")
    root = ET.fromstring(body_bytes)
    upload_id = ""
    for elem in root.iter():
        if elem.tag.split("}")[-1] == "UploadId" and elem.text:
            upload_id = elem.text.strip()
            break
    if not upload_id:
        raise RuntimeError("Missing UploadId from R2")
    pub_base = (public_base_url or "").strip().rstrip("/")
    pub_url = f"{pub_base}/{_aws_uri_encode(clean_key, encode_slash=False)}" if pub_base else ""
    return upload_id, clean_key, pub_url


def _s3_multipart_upload_part(endpoint, bucket, object_key, upload_id, part_number, chunk_bytes, access_key, secret_key, region="auto"):
    payload_hash = hashlib.sha256(chunk_bytes).hexdigest()
    ep, req_path, hdrs = _s3_sign_v4(
        "PUT",
        endpoint,
        bucket,
        object_key=object_key,
        query_pairs=[("partNumber", str(part_number)), ("uploadId", upload_id)],
        payload_hash=payload_hash,
        access_key=access_key,
        secret_key=secret_key,
        region=region,
    )
    status, resp_hdrs, resp_body = _s3_ipv4_request("PUT", ep, req_path, hdrs, body_bytes=chunk_bytes, timeout=90, retries=4)
    if status >= 400:
        raise RuntimeError(f"Part {part_number} HTTP {status}: {resp_body.decode('utf-8', errors='replace')[:180]}")
    etag = (resp_hdrs.get("etag") or "").strip()
    if not etag:
        raise RuntimeError(f"Missing ETag for part {part_number}")
    return etag


def _s3_multipart_complete(endpoint, bucket, object_key, upload_id, parts, access_key, secret_key, region="auto", public_base_url=""):
    sorted_parts = sorted(parts, key=lambda p: int(p["partNumber"]))
    xml_items = "".join(
        f"<Part><PartNumber>{int(p['partNumber'])}</PartNumber><ETag>{p['etag']}</ETag></Part>"
        for p in sorted_parts
    )
    xml_body = f"<CompleteMultipartUpload>{xml_items}</CompleteMultipartUpload>".encode("utf-8")
    payload_hash = hashlib.sha256(xml_body).hexdigest()
    ep, req_path, hdrs = _s3_sign_v4(
        "POST",
        endpoint,
        bucket,
        object_key=object_key,
        query_pairs=[("uploadId", upload_id)],
        extra_headers={"content-type": "application/xml"},
        payload_hash=payload_hash,
        access_key=access_key,
        secret_key=secret_key,
        region=region,
    )
    status, _, resp_body = _s3_ipv4_request("POST", ep, req_path, hdrs, body_bytes=xml_body, timeout=45, retries=3)
    if status >= 400:
        raise RuntimeError(f"Complete multipart HTTP {status}: {resp_body.decode('utf-8', errors='replace')[:220]}")
    pub_base = (public_base_url or "").strip().rstrip("/")
    pub_url = f"{pub_base}/{_aws_uri_encode(object_key, encode_slash=False)}" if pub_base else ""
    return object_key, pub_url


def _s3_multipart_abort(endpoint, bucket, object_key, upload_id, access_key, secret_key, region="auto"):
    ep, req_path, hdrs = _s3_sign_v4(
        "DELETE",
        endpoint,
        bucket,
        object_key=object_key,
        query_pairs=[("uploadId", upload_id)],
        access_key=access_key,
        secret_key=secret_key,
        region=region,
    )
    try:
        _s3_ipv4_request("DELETE", ep, req_path, hdrs, timeout=15, retries=2)
    except Exception:
        pass


def _s3_delete_object(endpoint, bucket, object_key, access_key, secret_key, region="auto"):
    ep, req_path, hdrs = _s3_sign_v4(
        "DELETE",
        endpoint,
        bucket,
        object_key=object_key,
        access_key=access_key,
        secret_key=secret_key,
        region=region,
    )
    status, _, _ = _s3_ipv4_request("DELETE", ep, req_path, hdrs, timeout=15, retries=2)
    return status < 400


def _s3_stream_put_from_rfile(
    rfile,
    total_bytes,
    endpoint,
    bucket,
    object_key,
    content_type,
    access_key,
    secret_key,
    region="auto",
    public_base_url="",
    job_id="",
):
    ep = _normalize_r2_endpoint(endpoint, bucket)
    parsed = urllib.parse.urlparse(ep)
    if not parsed.netloc or not bucket or not object_key:
        raise ValueError("Invalid endpoint, bucket, or object key")

    clean_key = object_key.lstrip("/")
    now = datetime.datetime.now(datetime.timezone.utc)
    amz_date = now.strftime("%Y%m%dT%H%M%SZ")
    date_stamp = now.strftime("%Y%m%d")
    scope = f"{date_stamp}/{region}/s3/aws4_request"

    base_path = parsed.path.rstrip("/")
    canonical_uri = _aws_uri_encode(f"{base_path}/{bucket}/{clean_key}", encode_slash=False)
    canonical_headers = (
        f"host:{parsed.netloc}\n"
        f"x-amz-content-sha256:UNSIGNED-PAYLOAD\n"
        f"x-amz-date:{amz_date}\n"
    )
    signed_headers = "host;x-amz-content-sha256;x-amz-date"
    canonical_req = (
        f"PUT\n{canonical_uri}\n\n"
        f"{canonical_headers}\n{signed_headers}\nUNSIGNED-PAYLOAD"
    )
    string_to_sign = (
        f"AWS4-HMAC-SHA256\n{amz_date}\n{scope}\n"
        f"{hashlib.sha256(canonical_req.encode('utf-8')).hexdigest()}"
    )
    sig_key = _sigv4_sign_key(secret_key, date_stamp, region, "s3")
    signature = hmac.new(sig_key, string_to_sign.encode("utf-8"), hashlib.sha256).hexdigest()
    auth_header = (
        f"AWS4-HMAC-SHA256 Credential={access_key}/{scope}, "
        f"SignedHeaders={signed_headers}, Signature={signature}"
    )

    if parsed.scheme == "http":
        conn = http.client.HTTPConnection(parsed.netloc, timeout=120)
    else:
        conn = http.client.HTTPSConnection(parsed.netloc, timeout=120)
    try:
        conn.putrequest("PUT", canonical_uri)
        conn.putheader("Host", parsed.netloc)
        conn.putheader("Content-Length", str(total_bytes))
        conn.putheader("Content-Type", content_type or "application/octet-stream")
        conn.putheader("x-amz-content-sha256", "UNSIGNED-PAYLOAD")
        conn.putheader("x-amz-date", amz_date)
        conn.putheader("Authorization", auth_header)
        conn.endheaders()

        remaining = total_bytes
        sent = 0
        if job_id:
            _R2_UPLOAD_PROGRESS[job_id] = {"sent": 0, "total": total_bytes, "done": False, "error": None}
        while remaining > 0:
            chunk = rfile.read(min(262144, remaining))
            if not chunk:
                break
            conn.send(chunk)
            sent += len(chunk)
            remaining -= len(chunk)
            if job_id:
                _R2_UPLOAD_PROGRESS[job_id] = {"sent": sent, "total": total_bytes, "done": False, "error": None}

        resp = conn.getresponse()
        resp_body = resp.read().decode("utf-8", errors="replace")[:300]
        if resp.status >= 300:
            err = f"Bucket HTTP {resp.status}: {resp_body or resp.reason}"
            if job_id:
                _R2_UPLOAD_PROGRESS[job_id] = {"sent": sent, "total": total_bytes, "done": True, "error": err}
            return False, clean_key, "", err
        pub_base = (public_base_url or "").strip().rstrip("/")
        pub_url = f"{pub_base}/{_aws_uri_encode(clean_key, encode_slash=False)}" if pub_base else ""
        if job_id:
            _R2_UPLOAD_PROGRESS[job_id] = {"sent": total_bytes, "total": total_bytes, "done": True, "error": None}
        return True, clean_key, pub_url, None
    finally:
        try:
            conn.close()
        except Exception:
            pass


def _panel_cookie_token(password, env):
    secret = (env.get("SUPABASE_ANON_KEY") or env.get("TMDB_API_KEY") or "cineaura").encode("utf-8")
    return hmac.new(secret, password.encode("utf-8"), hashlib.sha256).hexdigest()


def resolve_tmdb_ips():
    candidates = []
    if _DOH_IP_CACHE:
        candidates.append(_DOH_IP_CACHE)
    try:
        ip = socket.gethostbyname("api.themoviedb.org")
        if ip and not ip.startswith("127.") and not ip.startswith("49.44.") and ip != "0.0.0.0":
            if ip not in candidates:
                candidates.append(ip)
    except Exception:
        pass

    for doh in (
        "https://dns.google/resolve?name=api.themoviedb.org&type=A",
        "https://cloudflare-dns.com/dns-query?name=api.themoviedb.org&type=A",
    ):
        try:
            req = urllib.request.Request(doh, headers={"accept": "application/dns-json"})
            with urllib.request.urlopen(req, timeout=6) as resp:
                data = json.loads(resp.read().decode("utf-8"))
                for ans in data.get("Answer", []):
                    ip = ans.get("data")
                    if ans.get("type") == 1 and isinstance(ip, str) and ip not in candidates:
                        candidates.append(ip)
        except Exception:
            continue
    return candidates or ["api.themoviedb.org"]


def tmdb_get(path_and_query, env):
    global _DOH_IP_CACHE
    token = (env.get("TMDB_READ_TOKEN") or "").strip()
    api_key = (env.get("TMDB_API_KEY") or "").strip()
    if api_key and "api_key=" not in path_and_query:
        sep = "&" if "?" in path_and_query else "?"
        path_and_query = f"{path_and_query}{sep}api_key={urllib.parse.quote(api_key)}"

    headers = {"Accept": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"

    last_err = None
    for target_ip in resolve_tmdb_ips():
        conn = None
        try:
            ctx = ssl.create_default_context()
            raw_sock = socket.create_connection((target_ip, 443), timeout=8)
            tls_sock = ctx.wrap_socket(raw_sock, server_hostname="api.themoviedb.org")
            conn = http.client.HTTPSConnection("api.themoviedb.org", 443, timeout=8)
            conn.sock = tls_sock
            conn.request("GET", f"/3{path_and_query}", headers=headers)
            resp = conn.getresponse()
            body = resp.read().decode("utf-8")
            _DOH_IP_CACHE = target_ip
            return resp.status, json.loads(body)
        except Exception as e:
            last_err = e
            if _DOH_IP_CACHE == target_ip:
                _DOH_IP_CACHE = None
        finally:
            if conn:
                try:
                    conn.close()
                except Exception:
                    pass
    raise last_err if last_err else RuntimeError("TMDB request failed")


def clean_title_for_tmdb(raw):
    s = (raw or "").strip()
    s = re.sub(r"\.(mkv|mp4|mov|avi|webm|m3u8|ts)$", "", s, flags=re.IGNORECASE)
    # Join dotted acronyms like K.G.F -> KGF before replacing dots/underscores.
    s = re.sub(r"\b([A-Za-z])\.([A-Za-z])\.([A-Za-z])\b", r"\1\2\3", s)
    s = re.sub(r"[._-]+", " ", s)
    s = re.sub(
        r"\s+\b(2160p|1080p|720p|480p|360p|4k|uhd|hdr|web-?dl|webrip|hdrip|bluray|brrip|bdrip|dvdrip|hdts|hdtc|camrip|hdcam|pre-?dvd|jhs|ds4k|amzn|nf|hs|jc|zee5|sonyliv|voot|mx|hindi(?:[\s-]*(?:dubbed|dub|multi))?|multi(?:[\s-]*audio)?|dual[\s-]*audio|ddp\d*|aac\d*|esub|msub|x264|x265|hevc|hdhub4u)\b.*$",
        "",
        s,
        flags=re.IGNORECASE,
    )
    return re.sub(r"\s+", " ", s).strip()


def split_title_and_year(raw):
    cleaned = clean_title_for_tmdb(raw)
    m = re.match(r"^(.+?)\s+(19\d{2}|20\d{2})$", cleaned)
    if m and m.group(1).strip():
        return m.group(1).strip(), m.group(2)
    return cleaned, None


def search_tmdb_smart(kind, raw_query, env):
    query, year = split_title_and_year(raw_query)
    if not query:
        return 200, {"results": []}
    year_param = "first_air_date_year" if kind == "tv" else "year"
    qs = f"/search/{kind}?query={urllib.parse.quote(query)}&include_adult=false"
    if year:
        status, data = tmdb_get(f"{qs}&{year_param}={year}", env)
        if status < 400 and isinstance(data, dict) and data.get("results"):
            return status, data
    return tmdb_get(qs, env)


BANNED_TRAILER_LANGS = (
    "tamil",
    "kannada",
    "urdu",
    "malayalam",
    "tulu",
    "bhojpuri",
    "odia",
    "marathi",
    "bengali",
    "punjabi",
)


def is_allowed_trailer_for_title(yt_title, movie_title):
    yt_lower = (yt_title or "").lower()
    mv_lower = clean_title_for_tmdb(movie_title or "").lower()
    for lang in BANNED_TRAILER_LANGS:
        if re.search(rf"\b{lang}\b", yt_lower) and lang not in mv_lower:
            return False
    if re.search(r"\btelugu\b", yt_lower) and not re.search(r"\bhindi\b", yt_lower) and "telugu" not in mv_lower:
        return False

    stop_words = {"the", "and", "of", "in", "a", "an", "part", "movie"}
    mv_tokens = [
        w
        for w in re.sub(r"[^a-z0-9\s]", " ", mv_lower).split()
        if len(w) >= 2 and w not in stop_words and not re.match(r"^(19|20)\d{2}$", w)
    ]
    if not mv_tokens:
        return True
    yt_clean = re.sub(r"[^a-z0-9\s]", " ", yt_lower)
    yt_words = set(yt_clean.split())
    hits = sum(1 for tok in mv_tokens if tok in yt_words or (len(tok) >= 4 and tok in yt_clean))
    min_needed = len(mv_tokens) if len(mv_tokens) <= 2 else max(2, int((len(mv_tokens) * 0.6) + 0.99))
    return hits >= min_needed


def verify_youtube_trailer_for_title(yt_key, movie_title):
    if not yt_key:
        return False
    try:
        oembed_url = f"https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v={urllib.parse.quote(yt_key)}&format=json"
        req = urllib.request.Request(oembed_url, headers={"User-Agent": "CineAura-Admin/1.0"})
        with urllib.request.urlopen(req, timeout=5) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            yt_title = data.get("title") or ""
            return bool(yt_title) and is_allowed_trailer_for_title(yt_title, movie_title)
    except Exception:
        return False


def pick_verified_tmdb_trailer_key(videos_results, movie_title, is_gujarati=False):
    blocked_iso = {"ta", "kn", "ur", "ml", "te", "bn", "mr", "pa"}
    candidates = []
    for v in videos_results or []:
        if v.get("site") != "YouTube" or not v.get("key"):
            continue
        iso = str(v.get("iso_639_1") or "").lower()
        name = str(v.get("name") or "").lower()
        vtype = str(v.get("type") or "").lower()
        if iso in blocked_iso or any(b in name for b in ("tamil", "kannada", "urdu", "malayalam")):
            continue
        score = (10 if vtype == "trailer" else (4 if vtype == "teaser" else 0))
        if is_gujarati and iso == "gu":
            score += 6
        elif not is_gujarati and iso in ("hi", "en"):
            score += 6
        candidates.append((score, v["key"]))
    candidates.sort(key=lambda x: x[0], reverse=True)
    for _, key in candidates[:4]:
        if verify_youtube_trailer_for_title(key, movie_title):
            return key
    return None


def autofill_tmdb_metadata(body, env):
    tmdb_id = body.get("tmdb_id")
    title = (body.get("title") or "").strip()
    poster = (body.get("poster_url") or "").strip()
    backdrop = (body.get("backdrop_url") or "").strip()
    if tmdb_id and poster and backdrop:
        return body

    kind = "tv" if body.get("is_series") else "movie"
    try:
        if not tmdb_id and title:
            st, res = search_tmdb_smart(kind, title, env)
            hits = (res.get("results") or []) if st < 400 and isinstance(res, dict) else []
            if hits:
                tmdb_id = hits[0].get("id")
        if tmdb_id:
            st, d = tmdb_get(f"/{kind}/{tmdb_id}?append_to_response=videos", env)
            if st < 400 and isinstance(d, dict):
                p_path = d.get("poster_path")
                b_path = d.get("backdrop_path")
                body = dict(body)
                body["tmdb_id"] = tmdb_id
                tmdb_title = (d.get("title") or d.get("name") or "").strip()
                has_trailing_year = bool(re.match(r"^.+\s+(19\d{2}|20\d{2})$", title))
                if tmdb_title and (not title or has_trailing_year or re.search(r"\.(mkv|mp4|mov|avi)|_|(jhs|hdhub4u|hindi|ddp\d|esub|1080p|2160p|720p|web-?dl)", title, re.IGNORECASE)):
                    body["title"] = tmdb_title
                tmdb_rel = (d.get("release_date") or d.get("first_air_date") or "").strip()[:10]
                if tmdb_rel and len(tmdb_rel) == 10 and not body.get("explicit_release_date"):
                    body["release_at"] = f"{tmdb_rel}T00:00:00Z"
                tmdb_lang = (d.get("original_language") or "").strip().lower()
                if tmdb_lang and (not body.get("explicit_tmdb_id")):
                    if body.get("is_series"):
                        body["category"] = "web_series"
                        body["original_language"] = tmdb_lang if tmdb_lang in ("hi", "gu", "en") else "hi"
                    elif tmdb_lang == "gu":
                        body["category"] = "gujarati"
                        body["original_language"] = "gu"
                        body["primary_lang"] = "gu"
                    elif tmdb_lang in ("te", "ta", "kn", "ml"):
                        body["category"] = "south"
                        body["original_language"] = "hi"
                        body["primary_lang"] = "hi"
                    elif tmdb_lang in ("hi", "ur"):
                        body["category"] = "bollywood"
                        body["original_language"] = "hi"
                        body["primary_lang"] = "hi"
                    else:
                        body["original_language"] = "en"
                if not poster and p_path:
                    body["poster_url"] = f"https://image.tmdb.org/t/p/w780{p_path}"
                if not backdrop:
                    if b_path:
                        body["backdrop_url"] = f"https://image.tmdb.org/t/p/w1280{b_path}"
                    elif p_path:
                        body["backdrop_url"] = f"https://image.tmdb.org/t/p/w780{p_path}"
                if not (body.get("overview") or "").strip() and d.get("overview"):
                    body["overview"] = d["overview"]
                if not body.get("tagline") and d.get("tagline"):
                    body["tagline"] = d["tagline"]
                if not body.get("genres") and d.get("genres"):
                    body["genres"] = [g.get("name") for g in d["genres"] if g.get("name")]
                verified_yt = pick_verified_tmdb_trailer_key(
                    (d.get("videos") or {}).get("results") or [],
                    tmdb_title or title,
                    is_gujarati=(body.get("category") == "gujarati"),
                )
                body["trailer_yt_key"] = verified_yt or None
    except Exception:
        pass
    return body


def verify_stream_url_live(url):
    """Checks that an HTTP(S) .m3u8/.mp4 stream URL returns < 400 before publishing."""
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme not in ("http", "https"):
        return True, None
    ua = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/126.0.0.0 Safari/537.36"
    last_err = "Unreachable"
    for method, extra_headers in (("GET", {"Range": "bytes=0-512"}), ("HEAD", {})):
        req = urllib.request.Request(
            url,
            method=method,
            headers={"User-Agent": ua, **extra_headers},
        )
        try:
            with urllib.request.urlopen(req, timeout=8) as resp:
                if resp.status < 400:
                    return True, None
                last_err = f"HTTP {resp.status}"
        except urllib.error.HTTPError as e:
            last_err = f"HTTP {e.code}"
            if method == "GET":
                continue
            return False, last_err
        except Exception as e:
            last_err = str(e)
            if method == "GET":
                continue
            if "11001" in last_err or "getaddrinfo" in last_err:
                return False, "Stream URL host not reachable (check Cloudflare R2 URL or internet connection)."
            return False, last_err
    return False, last_err


def probe_stream_url_live(url):
    parsed = urllib.parse.urlparse((url or "").strip())
    if parsed.scheme not in ("http", "https") or not parsed.netloc:
        return {"ok": False, "error": "Enter a valid https:// movie link first."}
    ua = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/126.0.0.0 Safari/537.36"
    last_err = "Unreachable"
    for method, extra_headers in (("GET", {"Range": "bytes=0-512"}), ("HEAD", {})):
        req = urllib.request.Request(
            url,
            method=method,
            headers={"User-Agent": ua, **extra_headers},
        )
        try:
            with urllib.request.urlopen(req, timeout=10) as resp:
                ct = (resp.headers.get("Content-Type") or "").split(";")[0].strip().lower()
                if "text/html" in ct:
                    return {
                        "ok": False,
                        "statusCode": resp.status,
                        "contentType": ct,
                        "error": "URL returned a web page (HTML), not a direct MP4/MKV/M3U8 file. Use your R2 pub-xxx.r2.dev direct file URL!",
                    }
                total_bytes = None
                cr = resp.headers.get("Content-Range") or ""
                m_cr = re.search(r"/(\d+)$", cr.strip())
                if m_cr:
                    total_bytes = int(m_cr.group(1))
                elif method == "HEAD" and (resp.headers.get("Content-Length") or "").isdigit():
                    total_bytes = int(resp.headers["Content-Length"])
                size_label = ""
                if total_bytes and total_bytes > 0:
                    if total_bytes >= 1024 * 1024 * 1024:
                        size_label = f"{total_bytes / (1024 ** 3):.2f} GB"
                    else:
                        size_label = f"{round(total_bytes / (1024 ** 2))} MB"
                return {
                    "ok": True,
                    "statusCode": resp.status,
                    "contentType": ct or "video",
                    "acceptRanges": (resp.headers.get("Accept-Ranges") or "").lower() == "bytes" or resp.status == 206,
                    "sizeBytes": total_bytes,
                    "sizeLabel": size_label,
                }
        except urllib.error.HTTPError as e:
            last_err = f"HTTP {e.code}"
            if method == "GET":
                continue
            return {"ok": False, "statusCode": e.code, "error": last_err}
        except Exception as e:
            last_err = str(e)
            if method == "GET":
                continue
            return {"ok": False, "error": last_err}
    return {"ok": False, "error": last_err}


def _refresh_supabase_session(sb_url, sb_key):
    refresh_tok = _AUTH_SESSION.get("refresh_token")
    if not refresh_tok:
        return False
    status, data = http_json(
        f"{sb_url}/auth/v1/token?grant_type=refresh_token",
        method="POST",
        headers={"apikey": sb_key},
        payload={"refresh_token": refresh_tok},
    )
    if status < 400 and isinstance(data, dict) and data.get("access_token"):
        _AUTH_SESSION["access_token"] = data["access_token"]
        if data.get("refresh_token"):
            _AUTH_SESSION["refresh_token"] = data["refresh_token"]
        _save_auth_session()
        return True
    _AUTH_SESSION["access_token"] = None
    _AUTH_SESSION["refresh_token"] = None
    _AUTH_SESSION["email"] = None
    _save_auth_session()
    return False


def sync_tunnel_url_to_supabase(new_tunnel_url):
    """Updates all Supabase /media/ video_sources rows to the live tunnel URL."""
    base = (new_tunnel_url or "").strip().rstrip("/")
    if not base:
        return 0
    env = load_env()
    sb_url = (env.get("SUPABASE_URL") or "").rstrip("/")
    sb_key = env.get("SUPABASE_ANON_KEY") or ""
    if not sb_url or not sb_key:
        return 0

    if not _AUTH_SESSION.get("access_token") and _AUTH_SESSION.get("refresh_token"):
        _refresh_supabase_session(sb_url, sb_key)

    bearer = _AUTH_SESSION.get("access_token")
    if not bearer and not sb_key.startswith("sb_publishable_"):
        bearer = sb_key
    if not bearer:
        return 0

    headers = {"apikey": sb_key, "Authorization": f"Bearer {bearer}"}
    st, rows = http_json(
        f"{sb_url}/rest/v1/video_sources?select=id,stream_url&stream_url=ilike.*%2Fmedia%2F*",
        headers=headers,
    )
    if st == 401 and _refresh_supabase_session(sb_url, sb_key):
        headers["Authorization"] = f"Bearer {_AUTH_SESSION['access_token']}"
        st, rows = http_json(
            f"{sb_url}/rest/v1/video_sources?select=id,stream_url&stream_url=ilike.*%2Fmedia%2F*",
            headers=headers,
        )
    if st >= 400 or not isinstance(rows, list):
        return 0

    updated = 0
    for row in rows:
        sid = row.get("id")
        old_url = (row.get("stream_url") or "").strip()
        m = re.match(r"^https?://[^/]+(/media/.+)$", old_url)
        if not sid or not m:
            continue
        new_url = base + m.group(1)
        if new_url == old_url:
            continue
        pst, _ = http_json(
            f"{sb_url}/rest/v1/video_sources?id=eq.{urllib.parse.quote(str(sid))}",
            method="PATCH",
            headers={**headers, "Prefer": "return=minimal"},
            payload={"stream_url": new_url},
        )
        if pst < 400:
            updated += 1
    return updated


def http_json(url, method="GET", headers=None, payload=None):
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    req_headers = {"Accept": "application/json", **(headers or {})}
    if data is not None and "Content-Type" not in req_headers:
        req_headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, headers=req_headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            raw = resp.read().decode("utf-8")
            return resp.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read().decode("utf-8", errors="replace")
        try:
            parsed = json.loads(raw) if raw else {"message": str(e)}
        except Exception:
            parsed = {"message": raw or str(e)}
        return e.code, parsed


def _resolve_local_media_file(rel_name):
    cleaned_rel = (rel_name or "").lstrip("/\\")
    if not cleaned_rel:
        return None, None
    media_root = os.path.realpath(_LOCAL_MEDIA_STATE["dir"])
    candidate = os.path.realpath(os.path.join(media_root, cleaned_rel))
    ext = os.path.splitext(candidate)[1].lower()
    if (
        ext in _VIDEO_EXTS
        and os.path.commonpath([media_root, candidate]) == media_root
        and os.path.isfile(candidate)
    ):
        return candidate, ext

    # Fallback: match renamed movie file in root media directory by normalized title tokens.
    req_base = clean_title_for_tmdb(os.path.basename(cleaned_rel)).lower()
    req_tokens = [t for t in re.split(r"[^a-z0-9]+", req_base) if len(t) >= 2]
    if not req_tokens or not os.path.isdir(media_root):
        return None, None
    req_set = set(req_tokens)
    best_match = None
    best_score = 0
    try:
        for fn in os.listdir(media_root):
            f_ext = os.path.splitext(fn)[1].lower()
            if f_ext not in _VIDEO_EXTS:
                continue
            cand_path = os.path.realpath(os.path.join(media_root, fn))
            if not os.path.isfile(cand_path):
                continue
            fn_base = clean_title_for_tmdb(fn).lower()
            fn_tokens = set(t for t in re.split(r"[^a-z0-9]+", fn_base) if len(t) >= 2)
            overlap = len(req_set & fn_tokens)
            needed = len(req_set) if len(req_set) <= 2 else max(2, len(req_set) - 1)
            if overlap >= needed and overlap > best_score:
                best_score = overlap
                best_match = (cand_path, f_ext)
    except OSError:
        return None, None
    return best_match if best_match else (None, None)


class AdminHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, format, *args):
        return

    def _is_panel_unlocked(self, env):
        panel_pw = (env.get("ADMIN_PANEL_PASSWORD") or "").strip()
        if not panel_pw:
            return True
        raw_cookie = self.headers.get("Cookie", "")
        cookie = SimpleCookie()
        try:
            cookie.load(raw_cookie)
        except Exception:
            return False
        morsel = cookie.get("ca_admin")
        if not morsel:
            return False
        expected = _panel_cookie_token(panel_pw, env)
        return hmac.compare_digest(morsel.value, expected)

    def _send_json(self, status, data, extra_headers=None):
        body = json.dumps(data).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        if extra_headers:
            for k, v in extra_headers.items():
                self.send_header(k, v)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _read_json(self):
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length).decode("utf-8") if length > 0 else "{}"
        return json.loads(raw or "{}")

    def do_HEAD(self):
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path.startswith("/media/"):
            rel_name = urllib.parse.unquote(parsed.path[len("/media/"):])
            candidate, ext = _resolve_local_media_file(rel_name)
            if not candidate:
                self._send_json(404, {"error": "Video file not found"})
                return
            self._stream_video_file(candidate, ext, head_only=True)
            return
        if parsed.path == "/health":
            self._send_json(200, {"ok": True})
            return
        self.send_response(200)
        self.send_header("Connection", "close")
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        env = load_env()

        if parsed.path == "/health":
            self._send_json(200, {"ok": True})
            return

        if parsed.path.startswith("/media/"):
            rel_name = urllib.parse.unquote(parsed.path[len("/media/"):])
            candidate, ext = _resolve_local_media_file(rel_name)
            if not candidate:
                self._send_json(404, {"error": "Video file not found"})
                return
            self._stream_video_file(candidate, ext)
            return

        if parsed.path in ("/", "/index.html"):
            with open(HTML_PATH, "rb") as f:
                content = f.read()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(content)))
            self.end_headers()
            self.wfile.write(content)
            return

        if parsed.path == "/api/status":
            unlocked = self._is_panel_unlocked(env)
            r2_pub = (env.get("R2_PUBLIC_BASE_URL") or "").strip()
            r2_ep = (env.get("R2_ENDPOINT") or "").strip()
            r2_bucket = (env.get("R2_BUCKET") or "").strip()
            r2_ak = (env.get("R2_ACCESS_KEY_ID") or "").strip()
            r2_sk = (env.get("R2_SECRET_ACCESS_KEY") or "").strip()
            r2_reg = _r2_region_from_endpoint(r2_ep, env.get("R2_REGION") or "")
            r2_bucket_ready = bool(r2_ep and r2_bucket and r2_ak and r2_sk)
            self._send_json(
                200,
                {
                    "panelLocked": not unlocked,
                    "tmdbReady": bool(env.get("TMDB_API_KEY") or env.get("TMDB_READ_TOKEN")),
                    "gcoreReady": bool(env.get("GCORE_API_KEY")),
                    "r2Configured": bool(r2_pub or r2_bucket_ready),
                    "r2BucketReady": r2_bucket_ready,
                    "r2PublicBaseUrl": r2_pub if unlocked else "",
                    "r2Config": (
                        {
                            "publicBaseUrl": r2_pub,
                            "endpoint": r2_ep,
                            "bucket": r2_bucket,
                            "region": r2_reg,
                            "accessKeyId": r2_ak,
                            "hasSecret": bool(r2_sk),
                        }
                        if unlocked
                        else {}
                    ),
                    "supabaseReady": bool(env.get("SUPABASE_URL") and env.get("SUPABASE_ANON_KEY")),
                    "supabaseUrl": env.get("SUPABASE_URL", "") if unlocked else "",
                    "signedInEmail": _AUTH_SESSION.get("email") if unlocked else None,
                },
            )
            return

        if not self._is_panel_unlocked(env):
            self._send_json(401, {"error": "Panel locked. Enter ADMIN_PANEL_PASSWORD first."})
            return

        if parsed.path == "/api/gcore/videos":
            gcore_key = (env.get("GCORE_API_KEY") or "").strip()
            if not gcore_key:
                self._send_json(400, {"error": "GCORE_API_KEY missing in environment variables"})
                return
            items = []
            page = 1
            while page <= 20:
                status, data = http_json(
                    f"https://api.gcore.com/streaming/videos?per_page=100&page={page}",
                    headers={"Authorization": f"APIKey {gcore_key}"},
                )
                if status >= 400:
                    self._send_json(status, {"error": data})
                    return
                batch = data if isinstance(data, list) else data.get("results", [])
                if not batch:
                    break
                items.extend(batch)
                if len(batch) < 100:
                    break
                page += 1
            def _hydrate_one(v):
                if (
                    isinstance(v, dict)
                    and str(v.get("status", "")).lower() == "ready"
                    and not v.get("hls_url")
                    and not v.get("hls_cmaf_url")
                    and v.get("id")
                ):
                    st2, detail = http_json(
                        f"https://api.gcore.com/streaming/videos/{v['id']}",
                        headers={"Authorization": f"APIKey {gcore_key}"},
                    )
                    return detail if st2 < 400 and isinstance(detail, dict) else v
                return v

            with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
                hydrated = list(pool.map(_hydrate_one, items))
            self._send_json(200, {"videos": hydrated})
            return

        if parsed.path == "/api/tmdb/search":
            qs = urllib.parse.parse_qs(parsed.query)
            q = (qs.get("q") or [""])[0].strip()
            kind = "tv" if (qs.get("type") or ["movie"])[0] == "tv" else "movie"
            if not q:
                self._send_json(200, {"results": []})
                return
            try:
                if q.isdigit():
                    status, data = tmdb_get(f"/{kind}/{q}", env)
                    results = [data] if status < 400 and isinstance(data, dict) else []
                else:
                    status, data = search_tmdb_smart(kind, q, env)
                    results = (data.get("results") or [])[:10] if status < 400 else []
                self._send_json(200, {"results": results, "type": kind})
            except Exception as e:
                self._send_json(502, {"error": f"TMDB fetch error: {e}"})
            return

        if parsed.path == "/api/tmdb/details":
            qs = urllib.parse.parse_qs(parsed.query)
            tid = (qs.get("id") or [""])[0].strip()
            kind = "tv" if (qs.get("type") or ["movie"])[0] == "tv" else "movie"
            if not tid.isdigit():
                self._send_json(400, {"error": "Invalid TMDB id"})
                return
            try:
                status, data = tmdb_get(
                    f"/{kind}/{tid}?append_to_response=credits,videos", env
                )
                if status >= 400 or not isinstance(data, dict):
                    self._send_json(status, {"error": data})
                    return
                raw_cast = (data.get("credits") or {}).get("cast") or []
                cast = []
                for c in raw_cast[:12]:
                    prof = c.get("profile_path")
                    cast.append(
                        {
                            "name": c.get("name") or "Actor",
                            "character": c.get("character") or "Cast",
                            "profile_url": f"https://image.tmdb.org/t/p/w185{prof}" if prof else "",
                        }
                    )
                movie_name = (data.get("title") or data.get("name") or "").strip()
                orig_lang = str(data.get("original_language") or "").lower()
                trailer_key = pick_verified_tmdb_trailer_key(
                    (data.get("videos") or {}).get("results") or [],
                    movie_name,
                    is_gujarati=(orig_lang == "gu"),
                )
                ep_runtimes = data.get("episode_run_time") or []
                runtime = data.get("runtime") or (ep_runtimes[0] if ep_runtimes else (45 if kind == "tv" else 130))
                genres = [g.get("name") for g in (data.get("genres") or []) if g.get("name")]
                self._send_json(
                    200,
                    {
                        "runtime": int(runtime or 130),
                        "tagline": (data.get("tagline") or "").strip(),
                        "genres": genres,
                        "trailer_yt_key": trailer_key or "",
                        "cast": cast,
                    },
                )
            except Exception as e:
                self._send_json(502, {"error": f"TMDB details error: {e}"})
            return

        if parsed.path == "/api/supabase/titles":
            sb_url = (env.get("SUPABASE_URL") or "").rstrip("/")
            sb_key = env.get("SUPABASE_ANON_KEY") or ""
            if not sb_url or not sb_key:
                self._send_json(400, {"error": "Supabase not configured"})
                return
            bearer = _AUTH_SESSION.get("access_token") or sb_key
            headers = {"apikey": sb_key}
            if not sb_key.startswith("sb_publishable_") or _AUTH_SESSION.get("access_token"):
                headers["Authorization"] = f"Bearer {bearer}"
            all_titles = []
            offset = 0
            page_size = 500
            while offset < 10000:
                status, data = http_json(
                    f"{sb_url}/rest/v1/titles?select=*,video_sources(*)&order=created_at.desc,release_at.desc&offset={offset}&limit={page_size}",
                    headers=headers,
                )
                if status >= 400 or not isinstance(data, list):
                    self._send_json(status, data if isinstance(data, dict) else {"titles": data})
                    return
                all_titles.extend(data)
                if len(data) < page_size:
                    break
                offset += page_size
            self._send_json(200, {"titles": all_titles})
            return

        if parsed.path == "/api/local-media/list":
            media_dir = _LOCAL_MEDIA_STATE["dir"]
            files = []
            skip_dirs = {
                ".git", ".dart_tool", ".gradle", "build", "node_modules",
                "android", "ios", "windows", "linux", "macos", "__pycache__",
                "movie_app",
            }
            if os.path.isdir(media_dir):
                for root_walk, dirnames, fnames in os.walk(media_dir):
                    # Stay shallow (depth <= 1) and skip heavy project/build trees.
                    rel_dir = os.path.relpath(root_walk, media_dir)
                    depth = 0 if rel_dir == "." else rel_dir.count(os.sep) + 1
                    if depth >= 1:
                        dirnames[:] = []
                    else:
                        dirnames[:] = [
                            d for d in dirnames
                            if d not in skip_dirs and not d.startswith(".")
                        ]
                    for fn in sorted(fnames):
                        if os.path.splitext(fn)[1].lower() not in _VIDEO_EXTS:
                            continue
                        full_p = os.path.join(root_walk, fn)
                        rel_p = os.path.relpath(full_p, media_dir).replace("\\", "/")
                        try:
                            sz = os.path.getsize(full_p)
                        except OSError:
                            sz = 0
                        files.append(
                            {
                                "name": fn,
                                "relPath": rel_p,
                                "sizeMb": round(sz / (1024 * 1024)),
                            }
                        )
                    if len(files) >= 120:
                        break
            tunnel_running = bool(_TUNNEL_PROC and _TUNNEL_PROC.poll() is None)
            self._send_json(
                200,
                {
                    "dir": media_dir,
                    "tunnelUrl": _LOCAL_MEDIA_STATE.get("tunnel_url", ""),
                    "tunnelRunning": tunnel_running,
                    "cloudflaredInstalled": bool(shutil.which("ssh") or find_cloudflared_exe()),
                    "files": files,
                },
            )
            return

        if parsed.path == "/api/r2/files":
            ep = (env.get("R2_ENDPOINT") or "").strip()
            bucket = (env.get("R2_BUCKET") or "").strip()
            ak = (env.get("R2_ACCESS_KEY_ID") or "").strip()
            sk = (env.get("R2_SECRET_ACCESS_KEY") or "").strip()
            pub = (env.get("R2_PUBLIC_BASE_URL") or "").strip()
            reg = _r2_region_from_endpoint(ep, env.get("R2_REGION") or "")
            if not (ep and bucket and ak and sk):
                self._send_json(
                    200,
                    {
                        "ok": True,
                        "configured": False,
                        "publicBaseUrl": pub,
                        "files": [],
                    },
                )
                return
            try:
                files = _s3_list_objects(ep, bucket, ak, sk, region=reg, public_base_url=pub)
                self._send_json(
                    200,
                    {
                        "ok": True,
                        "configured": True,
                        "bucket": bucket,
                        "publicBaseUrl": pub,
                        "files": files,
                    },
                )
            except urllib.error.HTTPError as e:
                err_txt = e.read().decode("utf-8", errors="replace")[:260]
                self._send_json(
                    502,
                    {"ok": False, "configured": True, "error": f"Bucket HTTP {e.code}: {err_txt or e.reason}"},
                )
            except Exception as e:
                err_detail = str(e) or type(e).__name__
                self._send_json(
                    502,
                    {"ok": False, "configured": True, "error": f"Failed to load bucket: {err_detail}"},
                )
            return

        if parsed.path == "/api/r2/upload-progress":
            qs = urllib.parse.parse_qs(parsed.query)
            job_id = (qs.get("id") or [""])[0].strip()
            prog = _R2_UPLOAD_PROGRESS.get(job_id) or {"sent": 0, "total": 0, "done": False, "error": None}
            self._send_json(200, prog)
            return

        if parsed.path == "/api/supabase/requests":
            sb_url = (env.get("SUPABASE_URL") or "").rstrip("/")
            sb_key = env.get("SUPABASE_ANON_KEY") or ""
            if not sb_url or not sb_key:
                self._send_json(400, {"error": "Supabase not configured"})
                return
            bearer = _AUTH_SESSION.get("access_token") or sb_key
            headers = {"apikey": sb_key}
            if not sb_key.startswith("sb_publishable_") or _AUTH_SESSION.get("access_token"):
                headers["Authorization"] = f"Bearer {bearer}"
            status, data = http_json(
                f"{sb_url}/rest/v1/upload_requests?select=*&order=request_count.desc&limit=10",
                headers=headers,
            )
            if status >= 400:
                self._send_json(200, {"requests": []})
            else:
                self._send_json(200, {"requests": data if isinstance(data, list) else []})
            return

        self._send_json(404, {"error": "Not found"})

    def _stream_video_file(self, file_path, ext, head_only=False):
        mime = {
            ".mp4": "video/mp4",
            ".m4v": "video/mp4",
            ".mkv": "video/x-matroska",
            ".mov": "video/quicktime",
            ".webm": "video/webm",
        }.get(ext, "application/octet-stream")
        file_size = os.path.getsize(file_path)
        range_hdr = self.headers.get("Range")
        start = 0
        end = file_size - 1
        status = 200
        if range_hdr and range_hdr.startswith("bytes="):
            spec = range_hdr[6:].split(",")[0].strip()
            if "-" in spec:
                s_str, e_str = spec.split("-", 1)
                if s_str:
                    start = max(0, int(s_str))
                    end = min(file_size - 1, int(e_str)) if e_str else file_size - 1
                elif e_str:
                    suffix = int(e_str)
                    start = max(0, file_size - suffix)
                    end = file_size - 1
            if start >= file_size or start > end:
                self.send_response(416)
                self.send_header("Content-Range", f"bytes */{file_size}")
                self.send_header("Connection", "close")
                self.end_headers()
                return
            status = 206

        length = end - start + 1
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Connection", "close")
        self.send_header("Content-Length", str(length))
        if status == 206:
            self.send_header("Content-Range", f"bytes {start}-{end}/{file_size}")
        self.end_headers()
        if head_only:
            return

        try:
            with open(file_path, "rb") as f:
                f.seek(start)
                remaining = length
                while remaining > 0:
                    chunk = f.read(min(262144, remaining))
                    if not chunk:
                        break
                    self.wfile.write(chunk)
                    remaining -= len(chunk)
                self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
            pass

    def do_POST(self):
        parsed = urllib.parse.urlparse(self.path)
        env = load_env()

        if parsed.path == "/api/r2/multipart/part":
            if not self._is_panel_unlocked(env):
                self._send_json(401, {"ok": False, "error": "Panel locked. Unlock first."})
                return
            ep = (env.get("R2_ENDPOINT") or "").strip()
            bucket = (env.get("R2_BUCKET") or "").strip()
            ak = (env.get("R2_ACCESS_KEY_ID") or "").strip()
            sk = (env.get("R2_SECRET_ACCESS_KEY") or "").strip()
            reg = _r2_region_from_endpoint(ep, env.get("R2_REGION") or "")
            if not (ep and bucket and ak and sk):
                self._send_json(400, {"ok": False, "error": "Save your R2 / B2 Bucket credentials first."})
                return
            qs = urllib.parse.parse_qs(parsed.query)
            key = (qs.get("key") or [""])[0].strip()
            upload_id = (qs.get("uploadId") or [""])[0].strip()
            part_num = int((qs.get("partNumber") or ["0"])[0] or "0")
            total_bytes = int(self.headers.get("Content-Length") or "0")
            if not key or not upload_id or part_num < 1 or total_bytes <= 0:
                self._send_json(400, {"ok": False, "error": "Invalid multipart part parameters"})
                return
            buf = bytearray()
            rem = total_bytes
            while rem > 0:
                c = self.rfile.read(min(262144, rem))
                if not c:
                    break
                buf.extend(c)
                rem -= len(c)
            try:
                etag = _s3_multipart_upload_part(
                    ep,
                    bucket,
                    key,
                    upload_id,
                    part_num,
                    bytes(buf),
                    ak,
                    sk,
                    region=reg,
                )
                self._send_json(200, {"ok": True, "partNumber": part_num, "etag": etag})
            except Exception as e:
                self._send_json(502, {"ok": False, "error": str(e) or type(e).__name__})
            return

        if parsed.path == "/api/r2/upload":
            if not self._is_panel_unlocked(env):
                self._send_json(401, {"ok": False, "error": "Panel locked. Unlock first."})
                return
            ep = (env.get("R2_ENDPOINT") or "").strip()
            bucket = (env.get("R2_BUCKET") or "").strip()
            ak = (env.get("R2_ACCESS_KEY_ID") or "").strip()
            sk = (env.get("R2_SECRET_ACCESS_KEY") or "").strip()
            pub = (env.get("R2_PUBLIC_BASE_URL") or "").strip()
            reg = _r2_region_from_endpoint(ep, env.get("R2_REGION") or "")
            if not (ep and bucket and ak and sk):
                self._send_json(400, {"ok": False, "error": "Save your R2 / B2 Bucket credentials first."})
                return
            qs = urllib.parse.parse_qs(parsed.query)
            safe_name = os.path.basename((qs.get("filename") or [""])[0]).strip()
            job_id = (qs.get("jobId") or [""])[0].strip()
            total_bytes = int(self.headers.get("Content-Length") or "0")
            ct = (self.headers.get("Content-Type") or "application/octet-stream").strip()
            if not safe_name or total_bytes <= 0:
                self._send_json(400, {"ok": False, "error": "Missing filename or empty video file."})
                return
            try:
                ok, key, public_url, err = _s3_stream_put_from_rfile(
                    self.rfile,
                    total_bytes,
                    ep,
                    bucket,
                    safe_name,
                    ct,
                    ak,
                    sk,
                    region=reg,
                    public_base_url=pub,
                    job_id=job_id,
                )
                if ok:
                    self._send_json(200, {"ok": True, "key": key, "publicUrl": public_url})
                else:
                    self._send_json(502, {"ok": False, "error": err})
            except Exception as e:
                if job_id:
                    _R2_UPLOAD_PROGRESS[job_id] = {"sent": 0, "total": total_bytes, "done": True, "error": str(e)}
                self._send_json(502, {"ok": False, "error": f"Stream upload failed: {e}"})
            return

        body = self._read_json()

        if parsed.path == "/api/panel-login":
            panel_pw = (env.get("ADMIN_PANEL_PASSWORD") or "").strip()
            entered = (body.get("password") or "").strip()
            if not panel_pw or hmac.compare_digest(entered, panel_pw):
                tok = _panel_cookie_token(panel_pw, env) if panel_pw else "local"
                cookie_flags = "Path=/; HttpOnly; SameSite=Lax; Max-Age=604800"
                if self.headers.get("X-Forwarded-Proto") == "https":
                    cookie_flags += "; Secure"
                self._send_json(
                    200,
                    {"ok": True},
                    extra_headers={"Set-Cookie": f"ca_admin={tok}; {cookie_flags}"},
                )
            else:
                self._send_json(401, {"ok": False, "error": "Wrong Admin Panel Password"})
            return

        if not self._is_panel_unlocked(env):
            self._send_json(401, {"ok": False, "message": "Panel locked. Unlock first."})
            return

        if parsed.path == "/api/local-media/start-tunnel":
            ok, result = start_free_tunnel()
            if ok:
                synced = sync_tunnel_url_to_supabase(result)
                self._send_json(200, {"ok": True, "tunnelUrl": result, "syncedCount": synced})
            else:
                self._send_json(500, {"ok": False, "error": result})
            return

        if parsed.path == "/api/local-media/config":
            next_dir = (body.get("dir") or "").strip()
            next_tunnel = (body.get("tunnelUrl") or "").strip().rstrip("/")
            if next_dir:
                _LOCAL_MEDIA_STATE["dir"] = next_dir
            _LOCAL_MEDIA_STATE["tunnel_url"] = next_tunnel
            self._send_json(
                200,
                {
                    "ok": True,
                    "dir": _LOCAL_MEDIA_STATE["dir"],
                    "tunnelUrl": _LOCAL_MEDIA_STATE["tunnel_url"],
                },
            )
            return

        if parsed.path == "/api/supabase/signin":
            sb_url = (env.get("SUPABASE_URL") or "").rstrip("/")
            sb_key = env.get("SUPABASE_ANON_KEY") or ""
            status, data = http_json(
                f"{sb_url}/auth/v1/token?grant_type=password",
                method="POST",
                headers={"apikey": sb_key},
                payload={"email": body.get("email", ""), "password": body.get("password", "")},
            )
            if status < 400 and isinstance(data, dict) and data.get("access_token"):
                _AUTH_SESSION["access_token"] = data["access_token"]
                _AUTH_SESSION["refresh_token"] = data.get("refresh_token")
                _AUTH_SESSION["email"] = (data.get("user") or {}).get("email") or body.get("email")
                _save_auth_session()
                if _LOCAL_MEDIA_STATE.get("tunnel_url"):
                    sync_tunnel_url_to_supabase(_LOCAL_MEDIA_STATE["tunnel_url"])
                self._send_json(200, {"ok": True, "email": _AUTH_SESSION["email"]})
            else:
                self._send_json(status, {"ok": False, "error": data})
            return

        if parsed.path == "/api/supabase/publish":
            sb_url = (env.get("SUPABASE_URL") or "").rstrip("/")
            sb_key = env.get("SUPABASE_ANON_KEY") or ""
            if not sb_url or not sb_key:
                self._send_json(400, {"ok": False, "message": "Supabase missing in environment variables"})
                return

            headers = {
                "apikey": sb_key,
                "Prefer": "resolution=merge-duplicates,return=representation",
            }
            if _AUTH_SESSION.get("access_token"):
                headers["Authorization"] = f"Bearer {_AUTH_SESSION['access_token']}"
            elif not sb_key.startswith("sb_publishable_"):
                headers["Authorization"] = f"Bearer {sb_key}"
            else:
                self._send_json(
                    401,
                    {
                        "ok": False,
                        "needsRlsPolicy": False,
                        "message": "Enter your Supabase Admin Email & Password above and click Sign In first.",
                    },
                )
                return

            body = dict(body)
            body["explicit_tmdb_id"] = bool(body.get("tmdb_id"))
            body = autofill_tmdb_metadata(body, env)
            tmdb_id = body.get("tmdb_id")
            clean_title = (body.get("title") or "").strip()
            # Never store Tamil/Kannada/Urdu/Malayalam/Telugu or wrong-movie trailer keys.
            raw_yt_key = (body.get("trailer_yt_key") or "").strip()
            if raw_yt_key and not verify_youtube_trailer_for_title(raw_yt_key, clean_title):
                body["trailer_yt_key"] = None
            raw_orig_lang = str(body.get("original_language") or "hi").lower()
            if raw_orig_lang not in ("gu", "hi", "en"):
                body["original_language"] = "hi"
            raw_prim = str(body.get("primary_lang") or "hi").lower()
            if raw_prim not in ("gu", "hi", "en"):
                body["primary_lang"] = "hi"

            # Block dead/deleted 404 stream URLs and duplicate stream URLs already belonging to another movie.
            for chk_url in (
                (body.get("stream_url") or "").strip(),
                (body.get("hindi_dub_url") or "").strip(),
            ):
                if not chk_url:
                    continue
                is_live, stream_err = verify_stream_url_live(chk_url)
                if not is_live:
                    self._send_json(
                        400,
                        {
                            "ok": False,
                            "needsRlsPolicy": False,
                            "message": f"Stream URL check failed ({stream_err}). Video is deleted or not ready in Gcore/R2 yet — pick a READY video!",
                        },
                    )
                    return
                st_chk, existing_srcs = http_json(
                    f"{sb_url}/rest/v1/video_sources?select=title_id,stream_url,titles(id,title,tmdb_id)&stream_url=eq.{urllib.parse.quote(chk_url, safe='')}",
                    headers={"apikey": sb_key, "Authorization": headers["Authorization"]},
                )
                if st_chk < 400 and isinstance(existing_srcs, list):
                    for src_row in existing_srcs:
                        linked = src_row.get("titles") or {}
                        other_tmdb = linked.get("tmdb_id")
                        other_title = (linked.get("title") or "").strip()
                        same_tmdb = tmdb_id and other_tmdb and int(tmdb_id) == int(other_tmdb)
                        same_name = other_title and clean_title and clean_title_for_tmdb(other_title).lower() == clean_title_for_tmdb(clean_title).lower()
                        if linked and not same_tmdb and not same_name:
                            self._send_json(
                                409,
                                {
                                    "ok": False,
                                    "needsRlsPolicy": False,
                                    "message": f"Video mismatch blocked! That stream URL already belongs to \"{other_title}\". Select the matching Gcore video or click '+ Clear Form' first.",
                                },
                            )
                            return

            title_payload = {
                "media_type": "series" if body.get("is_series") else "movie",
                "category": body.get("category", "hollywood"),
                "original_language": body.get("original_language", "en"),
                "title": clean_title,
                "tagline": body.get("tagline") or "4K Studio Stream",
                "overview": (body.get("overview") or "").strip(),
                "poster_url": (body.get("poster_url") or "").strip(),
                "backdrop_url": (body.get("backdrop_url") or "").strip(),
                "genres": body.get("genres") or [],
                "rating": float(body.get("rating") or 8.0),
                "runtime_minutes": int(body.get("runtime_minutes") or 120),
                "release_at": body.get("release_at"),
                "status": body.get("status", "released"),
            }
            if body.get("trailer_yt_key"):
                title_payload["trailer_yt_key"] = body["trailer_yt_key"].strip()
            if tmdb_id:
                title_payload["tmdb_id"] = int(tmdb_id)

            existing_id = str(body.get("id") or "").strip()
            endpoint = f"{sb_url}/rest/v1/titles"
            req_method = "POST"
            req_headers = dict(headers)
            if existing_id and not tmdb_id:
                endpoint += f"?id=eq.{urllib.parse.quote(existing_id, safe='')}"
                req_method = "PATCH"
                req_headers["Prefer"] = "return=representation"
            elif tmdb_id:
                endpoint += "?on_conflict=tmdb_id"

            st1, res1 = http_json(endpoint, method=req_method, headers=req_headers, payload=title_payload)
            if st1 == 401 and _refresh_supabase_session(sb_url, sb_key):
                headers["Authorization"] = f"Bearer {_AUTH_SESSION['access_token']}"
                req_headers["Authorization"] = headers["Authorization"]
                st1, res1 = http_json(endpoint, method=req_method, headers=req_headers, payload=title_payload)
            if st1 >= 400 or not res1:
                msg = str(res1)
                needs_rls = (
                    st1 in (401, 403)
                    or "42501" in msg
                    or "policy" in msg.lower()
                    or "permission" in msg.lower()
                    or "titles_category_check" in msg.lower()
                )
                self._send_json(
                    st1 if st1 >= 400 else 500,
                    {"ok": False, "needsRlsPolicy": needs_rls, "message": res1},
                )
                return

            title_row = res1[0] if isinstance(res1, list) else res1
            title_id = title_row["id"]

            primary_stream = (body.get("stream_url") or "").strip()
            yt_vid = (body.get("youtube_video_id") or "").strip()
            hindi_dub_url = (body.get("hindi_dub_url") or "").strip()

            sources = []
            if primary_stream or yt_vid:
                src_row = {
                    "title_id": title_id,
                    "source_type": body.get("source_type", "r2_hls"),
                    "stream_url": primary_stream,
                    "quality": body.get("quality", "4K"),
                    "file_size_mb": int(body.get("file_size_mb") or 1800),
                    "is_downloadable": bool(body.get("is_downloadable", False)),
                    "audio_languages": [body.get("primary_lang", "en")],
                }
                if yt_vid:
                    src_row["youtube_video_id"] = yt_vid
                sources.append(src_row)

            if hindi_dub_url:
                sources.append(
                    {
                        "title_id": title_id,
                        "source_type": body.get("source_type", "r2_hls"),
                        "stream_url": hindi_dub_url,
                        "quality": body.get("quality", "4K"),
                        "file_size_mb": int(body.get("file_size_mb") or 1800),
                        "is_downloadable": bool(body.get("is_downloadable", False)),
                        "audio_languages": ["hi"],
                    }
                )

            if sources:
                if tmdb_id or existing_id:
                    http_json(
                        f"{sb_url}/rest/v1/video_sources?title_id=eq.{urllib.parse.quote(str(title_id))}",
                        method="DELETE",
                        headers=headers,
                    )
                st2, res2 = http_json(
                    f"{sb_url}/rest/v1/video_sources",
                    method="POST",
                    headers={**headers, "Prefer": "return=representation"},
                    payload=sources,
                )
                if st2 >= 400:
                    msg = str(res2)
                    needs_rls = st2 in (401, 403) or "42501" in msg or "policy" in msg.lower()
                    self._send_json(st2, {"ok": False, "needsRlsPolicy": needs_rls, "message": res2})
                    return

            self._send_json(200, {"ok": True, "title_id": title_id})
            return

        if parsed.path == "/api/supabase/delete":
            sb_url = (env.get("SUPABASE_URL") or "").rstrip("/")
            sb_key = env.get("SUPABASE_ANON_KEY") or ""
            tid = body.get("id", "")
            headers = {"apikey": sb_key}
            if _AUTH_SESSION.get("access_token"):
                headers["Authorization"] = f"Bearer {_AUTH_SESSION['access_token']}"
            elif not sb_key.startswith("sb_publishable_"):
                headers["Authorization"] = f"Bearer {sb_key}"
            else:
                self._send_json(
                    401,
                    {
                        "ok": False,
                        "needsRlsPolicy": False,
                        "message": "Enter your Supabase Admin Email & Password above and click Sign In first.",
                    },
                )
                return
            st, res = http_json(
                f"{sb_url}/rest/v1/titles?id=eq.{urllib.parse.quote(str(tid))}",
                method="DELETE",
                headers=headers,
            )
            self._send_json(200 if st < 400 else st, {"ok": st < 400, "detail": res})
            return

        if parsed.path == "/api/supabase/clear-all":
            sb_url = (env.get("SUPABASE_URL") or "").rstrip("/")
            sb_key = env.get("SUPABASE_ANON_KEY") or ""
            headers = {"apikey": sb_key}
            if _AUTH_SESSION.get("access_token"):
                headers["Authorization"] = f"Bearer {_AUTH_SESSION['access_token']}"
            elif not sb_key.startswith("sb_publishable_"):
                headers["Authorization"] = f"Bearer {sb_key}"
            else:
                self._send_json(
                    401,
                    {
                        "ok": False,
                        "needsRlsPolicy": False,
                        "message": "Enter your Supabase Admin Email & Password and click Sign In first.",
                    },
                )
                return
            st, res = http_json(
                f"{sb_url}/rest/v1/titles?id=not.is.null",
                method="DELETE",
                headers=headers,
            )
            if st == 401 and _refresh_supabase_session(sb_url, sb_key):
                headers["Authorization"] = f"Bearer {_AUTH_SESSION['access_token']}"
                st, res = http_json(
                    f"{sb_url}/rest/v1/titles?id=not.is.null",
                    method="DELETE",
                    headers=headers,
                )
            self._send_json(200 if st < 400 else st, {"ok": st < 400, "detail": res})
            return

        if parsed.path == "/api/r2/config":
            existing = _load_r2_config()
            pub = (body.get("publicBaseUrl") or "").strip().rstrip("/")
            bucket = (body.get("bucket") or "").strip()
            ep = _normalize_r2_endpoint(body.get("endpoint") or "", bucket)
            reg = _r2_region_from_endpoint(ep, body.get("region") or "")
            ak = (body.get("accessKeyId") or "").strip()
            sk_raw = (body.get("secretAccessKey") or "").strip()
            sk = sk_raw if sk_raw else (existing.get("R2_SECRET_ACCESS_KEY") or env.get("R2_SECRET_ACCESS_KEY") or "").strip()
            new_cfg = {
                "R2_PUBLIC_BASE_URL": pub,
                "R2_ENDPOINT": ep,
                "R2_BUCKET": bucket,
                "R2_REGION": reg,
                "R2_ACCESS_KEY_ID": ak,
                "R2_SECRET_ACCESS_KEY": sk,
            }
            saved = _save_r2_config(new_cfg)
            cors_ok, cors_msg = (False, "")
            if saved and ep and bucket and ak and sk:
                cors_ok, cors_msg = _s3_put_cors(ep, bucket, ak, sk, region=reg)
            self._send_json(
                200 if saved else 500,
                {
                    "ok": saved,
                    "r2BucketReady": bool(ep and bucket and ak and sk),
                    "corsEnabled": cors_ok,
                    "corsMessage": cors_msg,
                    "publicBaseUrl": pub,
                    "bucket": bucket,
                    "endpoint": ep,
                    "region": reg,
                    "hasSecret": bool(sk),
                    "error": None if saved else "Failed to write .r2.json",
                },
            )
            return

        if parsed.path == "/api/r2/presign":
            ep = (env.get("R2_ENDPOINT") or "").strip()
            bucket = (env.get("R2_BUCKET") or "").strip()
            ak = (env.get("R2_ACCESS_KEY_ID") or "").strip()
            sk = (env.get("R2_SECRET_ACCESS_KEY") or "").strip()
            pub = (env.get("R2_PUBLIC_BASE_URL") or "").strip()
            reg = _r2_region_from_endpoint(ep, env.get("R2_REGION") or "")
            if not (ep and bucket and ak and sk):
                self._send_json(400, {"ok": False, "error": "Save your R2 / B2 S3 Endpoint, Bucket, Access Key & Secret Key first."})
                return
            filename = (body.get("filename") or "").strip()
            safe_name = os.path.basename(filename).strip()
            if not safe_name:
                self._send_json(400, {"ok": False, "error": "Missing filename"})
                return
            try:
                upload_url, key, public_url = _s3_presign_put(
                    ep,
                    bucket,
                    safe_name,
                    ak,
                    sk,
                    region=reg,
                    expires=3600,
                    public_base_url=pub,
                )
                self._send_json(
                    200,
                    {
                        "ok": True,
                        "uploadUrl": upload_url,
                        "key": key,
                        "publicUrl": public_url,
                    },
                )
            except Exception as e:
                self._send_json(400, {"ok": False, "error": str(e)})
            return

        if parsed.path == "/api/r2/multipart/start":
            ep = (env.get("R2_ENDPOINT") or "").strip()
            bucket = (env.get("R2_BUCKET") or "").strip()
            ak = (env.get("R2_ACCESS_KEY_ID") or "").strip()
            sk = (env.get("R2_SECRET_ACCESS_KEY") or "").strip()
            pub = (env.get("R2_PUBLIC_BASE_URL") or "").strip()
            reg = _r2_region_from_endpoint(ep, env.get("R2_REGION") or "")
            if not (ep and bucket and ak and sk):
                self._send_json(400, {"ok": False, "error": "Save your R2 / B2 credentials first."})
                return
            safe_name = os.path.basename((body.get("filename") or "").strip()).strip()
            if not safe_name:
                self._send_json(400, {"ok": False, "error": "Missing filename"})
                return
            try:
                upload_id, key, public_url = _s3_multipart_start(
                    ep,
                    bucket,
                    safe_name,
                    (body.get("contentType") or "video/mp4").strip(),
                    ak,
                    sk,
                    region=reg,
                    public_base_url=pub,
                )
                self._send_json(200, {"ok": True, "uploadId": upload_id, "key": key, "publicUrl": public_url})
            except Exception as e:
                self._send_json(502, {"ok": False, "error": str(e) or type(e).__name__})
            return

        if parsed.path == "/api/r2/multipart/complete":
            ep = (env.get("R2_ENDPOINT") or "").strip()
            bucket = (env.get("R2_BUCKET") or "").strip()
            ak = (env.get("R2_ACCESS_KEY_ID") or "").strip()
            sk = (env.get("R2_SECRET_ACCESS_KEY") or "").strip()
            pub = (env.get("R2_PUBLIC_BASE_URL") or "").strip()
            reg = _r2_region_from_endpoint(ep, env.get("R2_REGION") or "")
            key = (body.get("key") or "").strip()
            upload_id = (body.get("uploadId") or "").strip()
            parts = body.get("parts") or []
            if not key or not upload_id or not parts:
                self._send_json(400, {"ok": False, "error": "Missing key, uploadId, or parts"})
                return
            try:
                out_key, public_url = _s3_multipart_complete(
                    ep, bucket, key, upload_id, parts, ak, sk, region=reg, public_base_url=pub
                )
                self._send_json(200, {"ok": True, "key": out_key, "publicUrl": public_url})
            except Exception as e:
                self._send_json(502, {"ok": False, "error": str(e) or type(e).__name__})
            return

        if parsed.path == "/api/r2/multipart/abort":
            ep = (env.get("R2_ENDPOINT") or "").strip()
            bucket = (env.get("R2_BUCKET") or "").strip()
            ak = (env.get("R2_ACCESS_KEY_ID") or "").strip()
            sk = (env.get("R2_SECRET_ACCESS_KEY") or "").strip()
            reg = _r2_region_from_endpoint(ep, env.get("R2_REGION") or "")
            key = (body.get("key") or "").strip()
            upload_id = (body.get("uploadId") or "").strip()
            if key and upload_id and ep and bucket and ak and sk:
                _s3_multipart_abort(ep, bucket, key, upload_id, ak, sk, region=reg)
            self._send_json(200, {"ok": True})
            return

        if parsed.path == "/api/stream/test":
            test_url = (body.get("url") or "").strip()
            result = probe_stream_url_live(test_url)
            self._send_json(200 if result.get("ok") else 400, result)
            return

        self._send_json(404, {"error": "Not found"})

    def _stream_video_file(self, file_path, ext, head_only=False):
        mime = {
            ".mp4": "video/mp4",
            ".m4v": "video/mp4",
            ".mkv": "video/x-matroska",
            ".mov": "video/quicktime",
            ".webm": "video/webm",
        }.get(ext, "application/octet-stream")
        file_size = os.path.getsize(file_path)
        range_hdr = self.headers.get("Range")
        start = 0
        end = file_size - 1
        status = 200
        if range_hdr and range_hdr.startswith("bytes="):
            spec = range_hdr[6:].split(",")[0].strip()
            if "-" in spec:
                s_str, e_str = spec.split("-", 1)
                if s_str:
                    start = max(0, int(s_str))
                    end = min(file_size - 1, int(e_str)) if e_str else file_size - 1
                elif e_str:
                    suffix = int(e_str)
                    start = max(0, file_size - suffix)
                    end = file_size - 1
            if start >= file_size or start > end:
                self.send_response(416)
                self.send_header("Content-Range", f"bytes */{file_size}")
                self.send_header("Connection", "close")
                self.end_headers()
                return
            status = 206

        length = end - start + 1
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Connection", "close")
        self.send_header("Content-Length", str(length))
        if status == 206:
            self.send_header("Content-Range", f"bytes {start}-{end}/{file_size}")
        self.end_headers()
        if head_only:
            return

        try:
            with open(file_path, "rb") as f:
                f.seek(start)
                remaining = length
                while remaining > 0:
                    chunk = f.read(min(262144, remaining))
                    if not chunk:
                        break
                    self.wfile.write(chunk)
                    remaining -= len(chunk)
                self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
            pass


def _tunnel_health_ok(url):
    if not url:
        return False
    try:
        with urllib.request.urlopen(f"{url}/health", timeout=6) as r:
            return r.status == 200
    except Exception:
        return False


def _tunnel_watchdog_loop():
    global _TUNNEL_PROC
    last_synced = ""
    while True:
        try:
            cur_url = _LOCAL_MEDIA_STATE.get("tunnel_url", "")
            proc_alive = bool(_TUNNEL_PROC and _TUNNEL_PROC.poll() is None)
            healthy = proc_alive and cur_url and _tunnel_health_ok(cur_url)
            if not healthy:
                if proc_alive:
                    try:
                        _TUNNEL_PROC.terminate()
                    except Exception:
                        pass
                    _TUNNEL_PROC = None
                _LOCAL_MEDIA_STATE["tunnel_url"] = ""
                ok, url = start_free_tunnel()
                if ok and url and url != last_synced:
                    synced = sync_tunnel_url_to_supabase(url)
                    last_synced = url
                    print(f"[Tunnel] LIVE: {url} (auto-synced {synced} Supabase stream URLs)")
        except Exception:
            pass
        time.sleep(15)


if __name__ == "__main__":
    server = ThreadingHTTPServer((HOST, PORT), AdminHandler)
    print(f"CineAura Browser Admin Panel running at http://{HOST}:{PORT}")
    server.serve_forever()
