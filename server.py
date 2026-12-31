import json
import os
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

TTL_SECONDS = 18 * 60
API_KEY = os.getenv("REPORT_API_KEY", "change-this-secret-key")
HOST = "0.0.0.0"
PORT = int(os.getenv("PORT", "8000"))

RARITY_RANK = {
    # Mythical
    "dragon": 100,
    "control": 98,
    "kitsune": 96,
    "magnet": 94,
    "tiger": 92,
    "leopard": 92,
    "yeti": 91,
    "spirit": 88,
    "gas": 86,
    "venom": 84,
    "shadow": 82,
    "dough": 80,
    "t-rex": 78,
    "trex": 78,
    "mammoth": 77,
    "gravity": 76,
    # Legendary
    "blizzard": 65,
    "pain": 63,
    "lightning": 61,
    "rumble": 61,
    "portal": 59,
    "phoenix": 57,
    "sound": 55,
    "spider": 53,
    "creation": 51,
    "barrier": 51,
    "love": 49,
    "buddha": 47,
    "quake": 45,
    # Rare
    "magma": 38,
    "ghost": 36,
    "rubber": 34,
    "light": 32,
    # Uncommon
    "diamond": 26,
    "eagle": 24,
    "falcon": 24,
    "dark": 22,
    "sand": 20,
    "ice": 18,
    "flame": 16,
    # Common
    "spike": 12,
    "smoke": 10,
    "bomb": 8,
    "spring": 7,
    "blade": 6,
    "chop": 6,
    "spin": 4,
    "rocket": 2,
}

MYTHICAL_FRUITS = {k for k, v in RARITY_RANK.items() if v >= 75}
STORE = {}


def cleanup(now):
    expired = [k for k, v in STORE.items() if (now - v["reported_at"]) > TTL_SECONDS]
    for k in expired:
        del STORE[k]


def fruit_rank(name):
    return RARITY_RANK.get(name.strip().lower(), 1)


def format_age(sec):
    sec = max(0, int(sec))
    return f"{sec // 60}m {sec % 60}s ago"


class Handler(BaseHTTPRequestHandler):
    def _send_json(self, code, data):
        body = json.dumps(data, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        parsed = urlparse(self.path)
        if parsed.path != "/api/fruits":
            return self._send_json(404, {"detail": "Not found"})

        qs = parse_qs(parsed.query)
        fruit_q = (qs.get("fruit", [""])[0]).strip().lower() or None
        mythical_only = (qs.get("mythical_only", ["false"])[0]).lower() == "true"

        now = time.time()
        cleanup(now)

        results = []
        for rec in STORE.values():
            lower_fruits = [f.lower() for f in rec["fruits"]]
            if fruit_q and not any(fruit_q in f for f in lower_fruits):
                continue
            if mythical_only and not any(f in MYTHICAL_FRUITS for f in lower_fruits):
                continue

            age_sec = now - rec["reported_at"]
            top_rank = max((fruit_rank(f) for f in rec["fruits"]), default=1)
            results.append({
                "placeId": rec["placeId"],
                "jobId": rec["jobId"],
                "fruits": rec["fruits"],
                "top_rank": top_rank,
                "age": format_age(age_sec),
                "age_seconds": int(age_sec),
            })

        results.sort(key=lambda x: (-x["top_rank"], x["age_seconds"]))
        return self._send_json(200, results)

    def do_POST(self):
        if self.path != "/api/reports":
            return self._send_json(404, {"detail": "Not found"})

        if self.headers.get("X-Api-Key") != API_KEY:
            return self._send_json(401, {"detail": "Invalid API key"})

        length = int(self.headers.get("Content-Length", "0"))
        try:
            payload = json.loads(self.rfile.read(length).decode("utf-8"))
        except Exception:
            return self._send_json(400, {"detail": "Invalid JSON"})

        place_id = payload.get("placeId")
        job_id = str(payload.get("jobId", "")).strip()
        fruits = payload.get("fruits")

        if not isinstance(place_id, int) or place_id <= 0 or len(job_id) < 4 or not isinstance(fruits, list) or not fruits:
            return self._send_json(422, {"detail": "Invalid payload"})

        now = time.time()
        cleanup(now)

        unique = list({str(f).strip(): None for f in fruits if str(f).strip()}.keys())
        sorted_fruits = sorted(unique, key=lambda f: (-fruit_rank(f), f.lower()))

        key = f"{place_id}:{job_id}"
        STORE[key] = {
            "placeId": place_id,
            "jobId": job_id,
            "fruits": sorted_fruits,
            "reported_at": now,
        }
        return self._send_json(200, {"status": "ok", "key": key, "fruits": sorted_fruits})


if __name__ == "__main__":
    server = ThreadingHTTPServer((HOST, PORT), Handler)
    print(f"Running on http://{HOST}:{PORT}")
    server.serve_forever()
