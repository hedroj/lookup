import json
import urllib.request

base = "http://127.0.0.1:8000"
uid = "test-user-1"


def req(method, path, data=None):
    headers = {"X-User-Id": uid, "Content-Type": "application/json"}
    body = None if data is None else json.dumps(data).encode()
    request = urllib.request.Request(base + path, data=body, headers=headers, method=method)
    with urllib.request.urlopen(request) as resp:
        raw = resp.read().decode()
        return json.loads(raw) if raw else None


print("health", req("GET", "/health"))
stores = req("GET", "/stores")
print("stores", len(stores), stores[0]["name"])
mon = req("PUT", "/stores/monitor", {"storeIds": ["amazon", "walmart", "bestbuy", "target"]})
print("monitored", sum(1 for s in mon if s["monitored"]))
w = req(
    "POST",
    "/watchers",
    {"query": "AirPods", "maxPrice": 150, "minDiscountPercent": 15, "storeIds": []},
)
print("watcher", w["id"], w["query"])
scan = req("POST", f"/watchers/{w['id']}/scan")
print("scan", scan["dealsFound"], scan["notificationsCreated"])
print("best", next((d["title"] for d in scan["deals"] if d["isBest"]), None))
notes = req("GET", "/notifications")
print("notes", len(notes), notes[0]["title"] if notes else None)
