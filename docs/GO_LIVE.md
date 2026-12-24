# Put Lookup online

The API runs on [Render](https://render.com) and the web app on [Vercel](https://vercel.com). Only the API holds store keys and talks to the stores.

**Cost:** about $7.25 US a month on Render ($7 for the smallest server that stays awake, $0.25 for a 1 GB disk), checked December 2026. See [Render's prices](https://render.com/pricing). Render's free plan does not work for Lookup: it sleeps after 15 minutes and loses the database.

## 1. Start the API on Render

1. Push `main` to GitHub.
2. In Render, choose **New > Blueprint** and connect the `lookup` repository. Render reads [`render.yaml`](../render.yaml).
3. Copy these values from `backend/.env` when Render asks for them: `EBAY_PRODUCTION_APP_ID`, `EBAY_PRODUCTION_CERT_ID`, `ETSY_KEYSTRING`, `ETSY_SHARED_SECRET`, `SERPAPI_KEY`. For `APP_URL`, enter `https://example.com` for now; step 2 gives you the real one.
4. Do **not** copy `REQUIRE_INVITES=false` or any `..._SSL_VERIFY` line.
5. When it is running, open `https://<your-service>.onrender.com/health`. It must show only `{"ok":true}`. If it lists the stores, invites are off: stop and fix that first.

## 2. Publish the web app on Vercel

From `app/`, with the Render address (the first line is needed only once):

```powershell
vercel project add lookup
.\deploy_web.ps1 -ApiUrl https://<your-service>.onrender.com -Deploy
```

Vercel prints the app's address. Set `APP_URL` in Render to it, under **Environment**, and save. Invite links start with this address, so it must be exactly yours (`lookup.vercel.app` belongs to someone else).

## 3. Create the invite links

In Render, open the service's **Shell**:

```bash
cd /opt/render/project/src/backend
python scripts/invites.py add "Your name"
python scripts/invites.py add "Sam"
```

Open your own link first and create a watcher. Then send each person theirs, privately.

The online database starts empty, so recreate your watchers there.

## 4. Quiet your own computer

Each database counts its own searches. Your computer and the server together could use more than your SerpApi plan allows. Once the server is live, set these in your local `backend/.env`:

```
SERPAPI_KEY=
BACKGROUND_SCANS=false
```

The searches your computer already made this month still count toward the plan. If many are used, lower `SERPAPI_MONTHLY_LIMIT` in Render until the plan renews.

## Later changes

- **API:** push to `main`, then choose **Manual Deploy** in Render. It is offline for a few seconds.
- **Web app:** run `deploy_web.ps1` again. If both changed, deploy the API first.
- **Backups:** Render keeps a daily copy of the disk for 7 days. Restoring one loses anything newer.
- **Someone's link leaked:** `python scripts/invites.py renew <id>` in the Render shell.
- **A store key leaked:** replace it at the store, then in Render.
