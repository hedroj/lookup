# How to restart Lookup so you actually see new changes

Lookup is **two programs**. Editing code does nothing on screen until **both** are running the new build.

| Piece | What it is | What “restart” means |
| --- | --- | --- |
| **API** | Python FastAPI on port **8000** | Stop every process using 8000, then start uvicorn again |
| **App** | Flutter (Chrome or Android) | Stop `flutter run`, then start it again. A browser refresh is not enough |

This project often ends up with **several old APIs still bound to 8000**. Windows will accept that. The browser then talks to the **oldest** server, which is why eBay empty-rows and icon fixes never show up.

Hot reload (`r` in the Flutter terminal) only patches Dart widgets. It does **not** restart the API, and it often does **not** reload fonts or `index.html`.

---

## 0. Open PowerShell in the project

```powershell
cd D:\CursorProjects\Lookup
$env:Path = "$env:USERPROFILE\flutter\bin;$env:Path"
```

Keep **two** PowerShell windows: one for the API, one for Flutter.

---

## 1. Stop everything on port 8000

In the API window:

```powershell
netstat -ano | findstr :8000
```

You want **no** `LISTENING` lines. If you see several `LISTENING` rows with **different PIDs**, that is the bug:

```
TCP    127.0.0.1:8000    0.0.0.0:0    LISTENING    9528
TCP    127.0.0.1:8000    0.0.0.0:0    LISTENING    50264
TCP    127.0.0.1:8000    0.0.0.0:0    LISTENING    46356
```

Stop **every** listener PID (repeat the number from the last column):

```powershell
Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue |
  Select-Object -ExpandProperty OwningProcess -Unique |
  ForEach-Object {
    Write-Host "Stopping PID $_"
    Stop-Process -Id $_ -Force -ErrorAction SilentlyContinue
  }
```

Confirm the port is free:

```powershell
netstat -ano | findstr :8000
```

If anything still says `LISTENING`, stop that PID with:

```powershell
Stop-Process -Id PASTE_PID_HERE -Force
```

Also stop any Flutter session: in the terminal where `flutter run` is active, press **Ctrl+C** until you get a prompt. Close every Lookup Chrome tab.

---

## 2. Start the API (exactly one process)

```powershell
cd D:\CursorProjects\Lookup\backend
python -m uvicorn app.main:app --reload --host 127.0.0.1 --port 8000
```

Leave this window open. You should see:

```
Uvicorn running on http://127.0.0.1:8000
Application startup complete.
```

Check it in the **same** PowerShell (new tab is fine):

```powershell
python -c "import urllib.request; print(urllib.request.urlopen('http://127.0.0.1:8000/health').read().decode())"
```

You want JSON like:

```json
{"ok":true,"ebay":{"env":"sandbox","host":"api.sandbox.ebay.com","configured":true,"usingSandbox":true}}
```

If this hangs or fails, the API is not the one the app will call. Fix step 1 before continuing.

Optional: open http://127.0.0.1:8000/docs — if that page is an old/different app, port 8000 is still stolen.

`--reload` only picks up **Python** file saves. If reload gets stuck on `Reloading...` and never prints `Application startup complete` again, go back to step 1 and start uvicorn once more.

---

## 3. Start the Flutter app from a clean process

**Do not** reuse an old Chrome tab. **Do not** rely on hot reload.

New PowerShell:

```powershell
cd D:\CursorProjects\Lookup
$env:Path = "$env:USERPROFILE\flutter\bin;$env:Path"
cd app
flutter pub get
flutter run -d chrome --web-port 5173
```

Wait until Chrome opens **by itself**. The terminal should show a debug URL and `To hot restart ... press "R"`.

Watchers live in the **API database**, not in Flutter. A full Chrome relaunch used to mint a new anonymous user id (empty list). Local web debug now reuses `lookup-local-web`, so the same watchers come back. Prefer **R** (hot restart) when you only need a UI refresh.

### If Chrome was already open

1. Close **all** tabs for `localhost` / Lookup.
2. Stop Flutter with Ctrl+C.
3. Run `flutter run -d chrome` again.

A normal refresh (F5) can keep a cached old JS bundle. A full `flutter run` rebuilds it.

### Android emulator

```powershell
cd D:\CursorProjects\Lookup\app
flutter devices
flutter run -d <device-id>
```

The emulator reaches the API at `http://10.0.2.2:8000` (already the default). The API must still be listening on the PC at `127.0.0.1:8000`.

---

## 4. After the app is open: rescan

Old deals stay in SQLite until you scan.

1. Home → pick a watcher (or create one: item, max price, min % off, include **eBay**).
2. Tap **Scan** (radar control on the watcher row).
3. Open **Deals**.

If eBay has no matches for that criteria, you should see a row:

- **No listings from eBay**
- A reason (sandbox empty, or listings that missed the price / % off)
- The criteria line, for example `Item: "AirPods" · Max $150 · Min 15% off`

Home “Best deals” hides those placeholders on purpose. **Deals** is the screen that shows them.

---

## 5. How you know the new build is running

| Check | Old / stuck build | New build |
| --- | --- | --- |
| Bottom bar icons | Lime **box with an X** | House, tag, bell, storefront |
| Deals after an eBay scan with no matches | eBay missing, or raw $200 listings with 0% off | An eBay **empty** row plus criteria |
| `netstat -ano \| findstr :8000` | Several `LISTENING` PIDs | **One** `LISTENING` PID |

In the Flutter terminal:

- `r` = hot reload (widgets only; **will not** fix icons or the API)
- `R` = hot restart (re-runs Dart; still will not replace a stale Chrome bundle if fonts were wrong — use a full `flutter run` after the icon fix)
- `q` = quit the app

---

## 6. Typical mistakes

- Starting a second `uvicorn` without killing the first. The new one “starts,” but Chrome still hits the old PID.
- Saving backend files and only pressing `r` in Flutter.
- Refreshing Chrome instead of quitting `flutter run`.
- Scanning once, then changing API code and expecting the old deal list to rewrite itself.

When in doubt: **kill 8000 → one uvicorn → Ctrl+C Flutter → close Lookup tabs → `flutter run -d chrome` → Scan**.
