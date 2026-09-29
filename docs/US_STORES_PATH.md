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
| **1** | **Best Buy US** | [developer.bestbuy.com](https://developer.bestbuy.com/) | Electronics, appliances | Best next retail store |
| **2** | **Etsy** | [Etsy Developer Portal](https://www.etsy.com/developers/) | Handmade / vintage / niche | Easy keys; weaker for appliances |
| **3** | **Walmart US** | [Walmart.io Affiliate API](https://walmart.io/apidocs/affiliates/introduction) + Impact publisher ID | Broad retail | More paperwork; `walmart-us` only |
| Later | Amazon | Associates + Creators API | Broad retail | Needs public website/app + sales |
| Skip | Best Buy CA, Walmart CA, Target, Home Depot, Newegg | — | — | No easy public shopper search API |

Use US catalogs only (`bestbuy.com`, `walmart.com`, eBay US browse). Do **not** treat the US Best Buy API key as covering `bestbuy.ca`.

---

## Phase 0 — Make the app honest

Before new APIs:

1. Kill demo price generation for non-live stores.
2. Non-configured stores return an **empty row** (“API not connected”) instead of fake discounts.
3. Optionally badge Discover stores: Live / Not connected.
4. Keep country detection; allow monitoring US stores from CA, but filter shipping in each adapter.

---

## Phase 1 — Best Buy US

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

## Phase 2 — Etsy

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

## Phase 3 — Walmart US (optional)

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

- `/health` shows configured flags: `ebay`, `bestbuy`, `etsy`, `walmart`
- Discover filter: “Show only live stores”
- Update README: demo engine → live US adapters
- Throttle periodic rescans so Best Buy rate limits are not burned

Still no App Store / Play Store / marketing site required.

---

## Suggested timeline

| When | Focus |
| --- | --- |
| First | Phase 0 (kill demos) + apply for Best Buy key |
| Next | Phase 1 Best Buy adapter + scan/test |
| After that | Phase 2 Etsy if a second live source is wanted |
| Later | Phase 3 Walmart US only if eBay + Best Buy feel thin |

---

## Architecture rule

Every live store follows the eBay contract:

```text
search_listings(query, country, match_mode) → list[deal dict] | None
```

`deal_engine` only ranks, filters, and stores. No scraping. No Google Shopping. No fake prices.

---

## Locked decision

**Path: eBay (done) → honest empty stores → Best Buy US → Etsy → maybe Walmart US.**

Skip publishing and Amazon until there is a real reason (public URL + deeper catalog).

---

## Status checklist

- [x] eBay live
- [x] Phase 0 — demo prices removed / empty rows for non-live stores
- [ ] Best Buy US key obtained
- [x] Best Buy US adapter built (add `BESTBUY_API_KEY` to go live)
- [x] Etsy key obtained
- [x] Etsy adapter live
- [ ] Walmart US key obtained
- [x] Walmart US adapter scaffolded (plug in keys to go live)
