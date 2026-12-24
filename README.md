# Lookup

Deal monitor for **Android**, **iOS**, and **Web**. One Flutter app plus a FastAPI backend.

You pick stores, set watchers (product + max price + minimum % off), and Lookup scans their **live APIs** (eBay and Etsy today; many more retailers through Google Shopping, Walmart US, and Best Buy US once their API keys are added). Stores without a configured API are hidden until they can return real listings.

eBay, Etsy, Walmart US, and Best Buy US use official retailer APIs. Google Shopping results come from SerpApi, a paid third-party service. Demo/invented prices are not shown. See [`docs/US_STORES_PATH.md`](docs/US_STORES_PATH.md) for the rollout plan.

## Layout

- [`backend/`](backend/) — FastAPI, SQLite, store catalog, deal engine
- [`app/`](app/) — Flutter client (Android, iOS, Web)

## IDE (Flutter beginner)

Stay in **Cursor** to write and run the app. Install the **Dart** and **Flutter** extensions.

Also install **Android Studio** (SDK + emulator) even if you never open a Kotlin file. Open the Flutter `app` folder (or `app/android` after a Gradle sync). Use **Chrome** for Web. **Xcode on a Mac** is required later for iPhone.

## Prerequisites

- Python 3.11+
- [Flutter SDK](https://docs.flutter.dev/get-started/install/windows) (Windows: Web + Android; macOS: add iOS)
- Chrome (Web)
- Android Studio / an Android device or emulator (optional). `flutter doctor` on this PC still wants the **Android SDK cmdline-tools** component before APKs can be built.
- Xcode on macOS (iOS only)

If Flutter was extracted to `%USERPROFILE%\flutter`, add it to PATH for the current PowerShell session:

```powershell
$env:Path = "$env:USERPROFILE\flutter\bin;$env:Path"
flutter doctor
```

**Restart (Windows):** if the UI looks unchanged or every icon is a lime box with an X, follow **[docs/RESTART.md](docs/RESTART.md)** — stop every process on port 8000, start one API, then fully quit and re-run Flutter. A browser refresh is not enough.

## Run the backend

```powershell
cd backend
python -m pip install -r requirements.txt
Copy-Item .env.example .env   # first time only
python -m uvicorn app.main:app --reload --host 127.0.0.1 --port 8000
```

API docs: http://127.0.0.1:8000/docs

Only people with an invite can use the API. To skip that while working on your own computer, set `REQUIRE_INVITES=false` in `backend/.env`. Never do so on a server that is online.

The Android emulator reaches the PC at `http://10.0.2.2:8000`. A physical phone on the same Wi‑Fi should use your PC’s LAN IP, for example:

```powershell
cd app
flutter run --dart-define=LOOKUP_API_URL=http://192.168.1.10:8000
```

## Run the apps

From `app/` after `flutter pub get`:

```powershell
# Web
flutter run -d chrome --web-port 5173

# Android emulator or USB phone (USB debugging on)
flutter devices
flutter run -d <device-id>

# iOS (macOS + Xcode only)
flutter run -d ios
```

First launch: Discover stores → check retailers → create a watcher (try “AirPods”, max $150, 15% off) → scan → ranked deals and an alert.

## Put it online

The API runs on Render and the web app on Vercel. Follow [`docs/GO_LIVE.md`](docs/GO_LIVE.md).

## Invite people

Each person gets a private link. It signs them in, so it should not be shared or posted. From `backend/`:

```powershell
python scripts/invites.py add "Sam"      # prints the link once
python scripts/invites.py list
python scripts/invites.py renew <id>     # new link; the old one stops working
python scripts/invites.py revoke <id>    # stops the link and that person's scans
```

- Set `APP_URL` in `backend/.env` to the web app's address, because links start with it.
- One link works on all of a person's devices. In the phone app, paste it on the first screen.
- To keep the watchers you already have, add `--user-id` with your current user id (`lookup-local-web` when running the web app in debug mode).
- Only a hash of each link is stored, so a lost link has to be renewed.

## MVP features

- Discover the connected stores available in your country and choose which to monitor
- Watchers with keywords, max price, and minimum discount; a deal can need both the price and the discount, or either one
- Minimum price and words to exclude, to leave out manuals, parts, and accessories
- Deactivate a watcher from the Watchers tab or its edit screen to stop scanning it and hide it and its deals; the Watchers tab lists all watchers, filtered by active or inactive
- Ranked deal feed with a best-deal badge
- Alerts only for deals you have not been told about, or whose price dropped by more than 1%; a deal counts as new again after 7 days away
- In-app banner on all platforms; local notifications on Android/iOS; browser notifications on Web when permitted
- The API scans active watchers every 2 hours (`SCAN_INTERVAL_MINUTES`), even while the app is closed, as long as the API is running; watchers pause when their owner has not opened the app for 14 days
- The open app checks for new results every 5 minutes and whenever you return to it

## How offers work

**Live today:** eBay (Browse API) and Etsy (Open API v3), each once its keys are set in `backend/.env`.

eBay allows 5,000 requests a day, so its results are reused for 15 minutes (`EBAY_REFRESH_MINUTES`), including by **Scan now**, and each listing's shipping rules are remembered for a week. If the limit still runs out, Lookup stops calling eBay until it resets and shows the last results (up to 48 hours old) or the reason there are none.

Etsy also allows 5,000 requests a day, and its results are reused for 15 minutes too (`ETSY_REFRESH_MINUTES`).

**Many stores at once, needs a SerpApi key:** Google Shopping. One search returns products from many retailers, each shown under its own name. Create a key at [serpapi.com](https://serpapi.com), set `SERPAPI_KEY` in `backend/.env`, and tick Google Shopping in any watcher that has its own store list.

- Searches are metered, so results are reused for 12 hours (`SERPAPI_REFRESH_HOURS`) and Lookup stops at 240 searches in any 31 days (`SERPAPI_MONTHLY_LIMIT`). `/health` shows how many are used.
- Those are spread out: 7 searches a day (`SERPAPI_DAILY_LIMIT`), one of them kept for new watchers. With more than 3 different searches, each one is reused for longer so they all get a turn (about 5 days with 30). Older results show their age.
- Changing a watcher's product, min price, or max price, or switching between needing both the price and the discount or either one, starts a new search. **Open store** on a Google Shopping deal can also use one, to find the retailer's own page.
- Coverage is whatever Google lists. Items with no previous price count as 0% off, and installment offers are skipped.

**Adapter ready, needs API keys:** Walmart US and Best Buy US. Each appears in the app as soon as its keys are added to `backend/.env` (see [`backend/.env.example`](backend/.env.example)).

**Hidden:** Amazon, Target, and every other catalog store without a configured API. They are not listed in Discover or the watcher editor and are not searched directly (Google Shopping may still return their products), so there are no fake prices or "not connected" rows. A connected store with no matches still shows an empty row explaining why.

More stores follow the same adapter pattern in [`docs/US_STORES_PATH.md`](docs/US_STORES_PATH.md). Lookup does not scrape store websites itself; SerpApi collects the Google Shopping results.
