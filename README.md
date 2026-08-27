# Lookup

Deal monitor for **Android**, **iOS**, and **Web**. One Flutter app plus a FastAPI backend.

You pick major US stores, set watchers (product + max price + minimum % off), and Lookup ranks matching demo deals and notifies you when a best deal appears.

This first version uses a **demo deal engine** and a curated store catalog. The API shape is ready to swap in official retailer feeds later. Live scraping of store sites is not included.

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
python -m uvicorn app.main:app --reload --host 127.0.0.1 --port 8000
```

API docs: http://127.0.0.1:8000/docs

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

## MVP features

- Discover a catalog of major US stores and choose which to monitor
- Watchers with keywords, max price, and minimum discount
- Ranked deal feed with a best-deal badge
- In-app banner on all platforms; local notifications on Android/iOS; browser notifications on Web when permitted
- Periodic rescan every 3 minutes while the app is open

## How offers work

This MVP uses a **demo deal engine**: it generates realistic-looking prices so the app flow can be tested. It does not scrape Amazon, Walmart, or other store sites (that typically violates their terms).

**Google Shopping does not scrape store pages either.** Retailers join Google Merchant Center and upload a product feed (title, price, availability, link, GTIN). Google ranks those listings in Shopping results and ads. The official way to read similar data is the [Google Content API for Shopping](https://developers.google.com/shopping-content) (needs a Merchant Center / Google Ads account) or a licensed comparison feed.

**Next step for real Lookup offers** is the same idea: plug official feeds into `backend/app/services/deal_engine.py` — for example Amazon Product Advertising API, eBay Browse API, Walmart Open API, or an affiliate network (Impact, CJ, Rakuten Advertising). The Flutter UI already expects that deal shape (store, title, prices, url).
