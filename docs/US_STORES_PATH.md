# US stores path (live APIs, easy enroll)

Personal Lookup goal: grow beyond eBay using **US stores with real APIs** that are easy to enroll in. No App Store / Play Store / marketing site required for this path. Skip Amazon until Lookup has a public face.

Related: [RESTART.md](RESTART.md) · [README](../README.md)

---

## Goal

- Keep Lookup as a **local deal watcher**
- Live catalogs only (no invented prices)
- Prefer stores with: public search API + simple key signup
- For CA users: still filter shipping the same way as eBay — **hide items that do not ship to the shopper**

---

## Store shortlist

| Priority | Store | Enroll | Catalog | Notes |
| --- | --- | --- | --- | --- |
| Done | **eBay** | Developer keys in `backend/.env` | Marketplace | Already live (Browse API) |
| Done | **Google Shopping** | [SerpApi](https://serpapi.com/) key, no approval | Many retailers in one search | Already live; metered; unofficial (SerpApi scrapes Google) |
| **1** (needs key) | **Best Buy US** | [developer.bestbuy.com](https://developer.bestbuy.com/) | Electronics, appliances | Adapter built; best next retail store |
| Done | **Etsy** | [Etsy Developer Portal](https://www.etsy.com/developers/) | Handmade / vintage / niche | Already live (Open API v3); weaker for appliances |
| **2** (needs keys) | **Walmart US** | [Walmart.io Affiliate API](https://walmart.io/apidocs/affiliates/introduction) + Impact publisher ID | Broad retail | Adapter built; more paperwork; `walmart-us` only |
| Later | Amazon | Associates + Creators API | Broad retail | Needs public website/app + sales |
| Skip | Best Buy CA, Walmart CA, Target, Home Depot, Newegg | — | — | No easy public shopper search API |

Use US catalogs only (`bestbuy.com`, `walmart.com`, eBay US browse). Do **not** treat the US Best Buy API key as covering `bestbuy.ca`.

---

## Phase 0 — Make the app honest (done)

1. Kill demo price generation for non-live stores.
2. **Hide** stores without a configured API from Discover, the watcher editor, and scans. A store appears as soon as its keys are in `backend/.env`.
3. A connected store with no matches still returns an **empty row** explaining why.
4. Keep country detection; allow monitoring US stores from CA, but filter shipping in each adapter.

---

## Phase 1 — Best Buy US (adapter built, needs API key)

**Why first:** Closest to eBay wiring, electronics-heavy, enrollment is “get a key.”

### You do

1. Create/login at BestBuy.com
2. Sign up at [developer.bestbuy.com](https://developer.bestbuy.com/)
3. Create an app / get API key
4. Put key in `backend/.env` (never commit)

### We build

```text
backend/app/services/bestbuy.py
  ├── is_configured()
  ├── search_listings(query, country, match_mode)
  └── map → title, url, imageUrl, currentPrice, originalPrice, discountPercent

deal_engine.py
  └── if store.id == "bestbuy-us": call bestbuy (same pattern as ebay)

backend/.env.example
  └── BESTBUY_API_KEY=
```

### Adapter rules

- Search `bestbuy.com` only
- Prefer sale vs regular price for discount %
- Respect rate limits (~5 req/s default)
- If country ≠ US: hide non-shippable items or clearly note US catalog / check shipping

**Done when:** a watcher with Best Buy monitored returns real SKUs, not placeholders.

---

## Phase 2 — Etsy (done)

**Why second:** Easy keys; proves multi-store live path; different catalog from Best Buy.

### You do

1. Register an app at Etsy Developers
2. Get `keystring` + `shared_secret`
3. Add to `backend/.env`

### We build

- `backend/app/services/etsy.py`
- `deal_engine` branch for store id `etsy`

**Done when:** keyword search returns live listings with prices and images.

---

## Phase 3 — Walmart US (optional; adapter built, needs API keys)

**Why third:** Broad general merchandise; enrollment heavier than Best Buy.

### You do

1. Walmart.io app + credentials
2. Impact affiliate / publisher ID if required for `/search`
3. Env vars for keys + publisher ID

### We build

- `backend/app/services/walmart.py` for **`walmart-us` only** (not `walmart-ca`)

**Defer if:** Impact approval stalls. eBay + Best Buy is already a solid personal stack.

---

## Phase 4 — Local polish

- `/health` shows configured flags: `ebay`, `bestbuy`, `etsy`, `walmart`, plus `googleShopping` usage
- Discover shows only live stores (done; no filter needed)
- README describes the live adapters (done)
- Throttle periodic rescans so Best Buy rate limits are not burned

Still no App Store / Play Store / marketing site required.

---

## Suggested timeline

| When | Focus |
| --- | --- |
| Done | Phase 0 (demos removed, unconnected stores hidden) + Phase 2 Etsy + Google Shopping |
| Next | Phase 1: get the Best Buy key, then scan/test |
| Later | Phase 3: get Walmart US keys only if eBay + Etsy + Google Shopping + Best Buy feel thin |

---

## Architecture rule

Every live store follows the eBay contract:

```text
search_listings(query, country, match_mode) → list[deal dict] | None
```

`deal_engine` only ranks, filters, and stores. No scraping by Lookup itself. No fake prices.

**Exception:** Google Shopping comes from SerpApi, because store API approvals proved slow. It is cached and capped (`SERPAPI_REFRESH_HOURS`, `SERPAPI_MONTHLY_LIMIT`). Review SerpApi's terms and legal position before publishing Lookup.

---

## Locked decision

**Path: eBay (done) → hide unconnected stores (done) → Etsy (done) → Google Shopping (done) → Best Buy US → maybe Walmart US.**

Skip publishing and Amazon until there is a real reason (public URL + deeper catalog).

---

## Status checklist

- [x] eBay live
- [x] Google Shopping adapter live
- [x] SerpApi key obtained
- [x] Phase 0 — demo prices removed / stores without a configured API hidden
- [ ] Best Buy US key obtained
- [x] Best Buy US adapter built (add `BESTBUY_API_KEY` to go live)
- [x] Etsy key obtained
- [x] Etsy adapter live
- [ ] Walmart US key obtained
- [x] Walmart US adapter scaffolded (plug in keys to go live)
