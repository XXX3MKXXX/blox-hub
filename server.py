import json
import os
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

DEFAULT_API_KEY = "6c930663a6b27bdc3af7d89ae4797586"
REPORT_API_KEY = os.environ.get("REPORT_API_KEY", DEFAULT_API_KEY).strip() or DEFAULT_API_KEY
MAX_AGE_SECONDS = 18 * 60
MYTHICAL_THRESHOLD = 75

RARITY_RANK = {
    "rocket": 10,
    "spin": 15,
    "blade": 20,
    "spring": 25,
    "bomb": 30,
    "smoke": 35,
    "spike": 40,
    "flame": 45,
    "falcon": 50,
    "ice": 52,
    "sand": 54,
    "dark": 56,
    "diamond": 58,
    "light": 60,
    "rubber": 62,
    "barrier": 64,
    "ghost": 66,
    "magma": 68,
    "quake": 70,
    "buddha": 72,
    "love": 73,
    "spider": 74,
    "sound": 75,
    "phoenix": 76,
    "portal": 78,
    "rumble": 80,
    "pain": 81,
    "blizzard": 82,
    "gravity": 84,
    "mammoth": 86,
    "t-rex": 88,
    "trex": 88,
    "dough": 90,
    "shadow": 91,
    "venom": 92,
    "control": 93,
    "gas": 94,
    "spirit": 95,
    "leopard": 96,
    "yeti": 97,
    "kitsune": 98,
    "dragon": 100,
}

STORE = {}
STORE_LOCK = threading.Lock()


def fruit_rank(name: str) -> int:
    return RARITY_RANK.get((name or "").strip().lower(), 0)


def prune_old_reports(now: float) -> None:
    expired = [
        key for key, item in STORE.items()
        if (now - item["updated_at"]) > MAX_AGE_SECONDS
    ]
    for key in expired:
        del STORE[key]


class HubHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, format, *args):
        return

    def _send_json(self, status_code: int, payload) -> None:
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status_code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, X-Api-Key")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self._send_json(200, {"ok": True})

    def do_GET(self):
        parsed = urlparse(self.path)
        if parsed.path in ("/", "/health"):
            self._send_json(200, {"status": "ok"})
            return

        if parsed.path != "/api/fruits":
            self._send_json(404, {"detail": "Not found"})
            return

        params = parse_qs(parsed.query)
        mythical_only = params.get("mythical_only", ["false"])[0].lower() in ("1", "true", "yes")
        fruit_filter = (params.get("fruit", [""])[0] or "").strip().lower()

        now = time.time()
        results = []
        with STORE_LOCK:
            prune_old_reports(now)
            for item in STORE.values():
                fruits = list(item["fruits"])
                if fruit_filter and not any(fruit_filter in f.lower() for f in fruits):
                    continue
                if mythical_only and not any(fruit_rank(f) >= MYTHICAL_THRESHOLD for f in fruits):
                    continue

                age_sec = max(0, int(now - item["updated_at"]))
                results.append({
                    "placeId": item["placeId"],
                    "jobId": item["jobId"],
                    "fruits": fruits,
                    "topRank": item["topRank"],
                    "age": f"{age_sec}s",
                    "updatedAt": item["updated_at"],
                })

        results.sort(key=lambda x: (-x["topRank"], x["updatedAt"]))
        for r in results:
            r.pop("updatedAt", None)

        self._send_json(200, results)

    def do_POST(self):
        parsed = urlparse(self.path)
        if parsed.path != "/api/reports":
            self._send_json(404, {"detail": "Not found"})
            return

        provided_key = (self.headers.get("X-Api-Key") or "").strip()
        if provided_key != REPORT_API_KEY:
            self._send_json(401, {"detail": "Invalid API key"})
            return

        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            length = 0

        if length <= 0 or length > 1_000_000:
            self._send_json(400, {"detail": "Invalid body length"})
            return

        raw = self.rfile.read(length)
        try:
            data = json.loads(raw.decode("utf-8"))
        except Exception:
            self._send_json(400, {"detail": "Invalid JSON"})
            return

        if not isinstance(data, dict):
            self._send_json(400, {"detail": "JSON object required"})
            return

        place_id = data.get("placeId")
        job_id = str(data.get("jobId") or "").strip()
        fruits = data.get("fruits")

        if not isinstance(place_id, int) or not job_id or not isinstance(fruits, list):
            self._send_json(400, {"detail": "placeId, jobId, and fruits are required"})
            return

        cleaned_fruits = []
        for f in fruits:
            name = str(f or "").strip()
            if name:
                cleaned_fruits.append(name)

        cleaned_fruits.sort(key=lambda name: (-fruit_rank(name), name.lower()))
        top_rank = max([fruit_rank(name) for name in cleaned_fruits], default=0)

        now = time.time()
        key = f"{place_id}:{job_id}"
        record = {
            "placeId": place_id,
            "jobId": job_id,
            "fruits": cleaned_fruits,
            "topRank": top_rank,
            "updated_at": now,
        }

        with STORE_LOCK:
            prune_old_reports(now)
            STORE[key] = record

        self._send_json(200, {"status": "stored", "jobId": job_id, "topRank": top_rank})


def main():
    port = int(os.environ.get("PORT", "10000"))
    server = ThreadingHTTPServer(("0.0.0.0", port), HubHandler)
    print(f"Blox Hub server running on 0.0.0.0:{port}")
    server.serve_forever()


if __name__ == "__main__":
    main()
