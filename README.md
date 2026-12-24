# Forever Market Watch — v0.6.9 (beta candidate)

For **WoW Forever, interface 16001**. Use the standalone addon ZIP for in-game pricing, watch groups, history and alerts. No desktop download or other addon is required.

[Setup and recovery](docs/SUPPORT.md) · [Feedback](https://github.com/JimmyMcBride/forever-market-watch/issues/new/choose) · [License](LICENSE) · [Credits](CREDITS.md) · [Release checklist](docs/RELEASE.md)

Market Watch automatically matches EllesmereUI when it is active. With EllesmereUI disabled, the same watchlists and settings use Classic controls.

## In-game quick start

Copy the inner `ForeverMarketWatch` folder into `_forever_/Interface/AddOns/` and restart WoW. When upgrading a companion installation, preserve the generated `MarketData.lua`, `PriceHistoryData.lua` and `MarketHistoryData.lua` files or sync again. Live pricing works without Python or a desktop app.

1. Open **Auction House → Market Watch → Scan AH** for a full update. The footer shows progress, the last successful scan, item count and any cooldown. Stay at the auctioneer and avoid other searches until the scan finishes. If no listings arrive within 10 seconds or the listing batch is unusable, Market Watch tries the paged AH summary. During the 15-minute full-scan cooldown, click **Scan AH** to request a summary directly. Automatic scans wait for another eligible opening. Summary prices show the minimum and total supply, with no estimate of quantity at the minimum or bulk cost. Groups containing your auctions are skipped. An interruption preserves previous quotes.
2. Browse an item in Blizzard's auction UI or Auctionator. A matching complete search refreshes that item automatically. Cached views, partial results and hovers do not trigger extra queries. For an explicit refresh, open an item and select **Check Live Price**.
3. Hover a price to see its source, age and supply. Open an item and enter a quantity for a purchase estimate. Estimates use the cheapest unit prices first and include required whole stacks. They do not guarantee the cheapest possible combination of stacks or place orders.
4. Open **Price settings** or `/fmw settings`. Automatic scanning on AH open defaults off. Browsing updates default on. Both settings are independent.

## Loot Advisor

When a drop needs a bag slot, a green outline means an eligible stack is worth less. Open Blizzard bags and hover the outlined loot icon to compare. Green marks cheaper stacks meeting your minimum gain. Pulsing gold marks the cheapest. The tooltip shows the estimated gain from replacing that entire stack. You always decide what to keep. Market Watch never deletes items or accepts a prompt.

- Works without an active farm. In `/fmw settings` → **Loot Advisor**, toggle **Loot Advisor** or set **Minimum gain (silver)**. Zero allows any positive gain.
- Press **Ctrl + Alt** while hovering an open bag slot to protect or unprotect that item ID account-wide.
- Candidates include unbound consumables, trade goods, poor junk and poor equipment. Locked, bound, quest, rare or better, unidentified and protected items are excluded. Protect anything you need for personal use. Custom bag or loot frames may not show outlines.
- The same vendor and AH rules apply to both stacks. A missing AH price can underestimate an item. Check the tooltip before deleting anything. No advice appears when the loot fits existing stacks or a compatible empty slot.

Uses Market Watch’s maximum quote age, verified market prices and vendor fallback. Low demand or more than four days of stock uses vendor value. No farm session or desktop sync is required. If you used Forever Grind 0.5.0, keep both addons enabled on first login after upgrading. Advisor imports the toggle, minimum gain, protected items, AH toggle and cut once. Grind’s session estimates keep their own price source.

## Vendor deals

Choose **Watchlist → Vendor deals** or type `/fmw vendor`. Use **Scan AH** at an auctioneer to refresh prices. **Recheck** compares existing quotes with vendor sell prices again, including newly cached items.

Deals rank by estimated profit per item (vendor sell price minus lowest buyout). **At ask** shows units at that price when known. A dash means the source only reports a minimum. Expired quotes and items without a known sell price are skipped. Click an item and use **Check Live Price** before buying. Equipment prices can include different variants. Verify the exact item's sell price and the full stack cost. Buy and sell manually.

### Reading prices

The newest complete observation wins. At the same time, an item search takes priority over a full scan, followed by the hourly snapshot. **Fresh** lasts 30 minutes by default. **Aging** lasts through two hours. Older prices show **Last known** and cannot supply a current purchase estimate. **Unknown** means no usable quote. **No listings** means a complete result found no eligible buyouts.

**Large price gap** flags a next tier at least twice the lowest unit price. **Limited supply** flags a single available unit. Both warnings, the gap multiple, freshness thresholds and source and freshness display are configurable. Identifiable own listings and bid-only auctions are excluded. A character's other sellers may be unknown until those characters have logged in with this version.

Watch groups are account-wide. Saved quotes are scoped to the detected region, ruleset, realm or shared pool, and auction house. Check the market label when changing characters or using a neutral house. Unverified markets use session-only data. Reloading preserves the original observation time for saved quotes.

## Local history and alerts

Click an item name and choose **Local**. Each UTC hour retains the last completed observation for every item for up to 24 hours. Watched items also retain daily observations for up to 30 days. Adding a watch can pick up recent points. Removing it stops new daily points and leaves old ones to expire. Gaps mean no observation. Amber marks indicate a confirmed empty result. Hover a point for the timestamp, price and source.

Use **Price settings → History** to adjust retention or pause recording. Shortening retention prunes older data. **Clear Local Price History** requires confirmation and clears history across all markets. Your latest quotes, transactions, watchlists, alerts and companion data stay intact.

Under **Price settings → Alerts**, select a watched item and enter a per-unit buy or sell threshold in gold, silver and copper. The first local price establishes a baseline. A crossing at or below the buy threshold or at or above the sell threshold posts a chat message. Each direction has a 15-minute cooldown per item and verified market. After an empty result, the next quote sets a new baseline. Removing a watch deletes its alerts. Desktop alerts run separately. Hourly imports never trigger chat alerts.

## Optional hourly companion

Open **Price settings → Companion** or `/fmw companion` for the loaded market, data age and a copyable [project address](https://github.com/JimmyMcBride/forever-market-watch). The first-use shortcut can be dismissed. No Windows installer has been published yet. When it becomes available, confirm the detected Forever folder or browse to it, choose **Sync now** and wait for success. Start WoW or use `/reload` and check the loaded time on this page. Background process status belongs to the desktop app.

The addon accepts legacy exports and format version 1. Versioned files identify their market. Invalid and future snapshots cannot replace local observations. A stale import remains available for reference. Only install Lua files from a trusted source. WoW executes them before the addon can validate their contents.


## Legacy Linux utility

Use one watcher at a time. The Linux-first Python 3.10+ utility provides US Normal Alliance history and estimates from Auction House TK market `us-2-111`. Use the full source distribution for these steps.

1. Extract this archive to a permanent location, e.g. `~/Apps/forever-market-watch`.
2. In that directory, install into the real WoW Forever AddOns folder:
   ```sh
   python3 fmw.py install --addons '/actual/path/World of Warcraft/_forever_/Interface/AddOns'
   python3 fmw.py sync
   ```
   Replace the quoted path with your actual path. If WoW is installed using Wine/Lutris/Bottles, find the folder inside its prefix. Do not point at `_retail_` or `_classic_`.
3. Restart WoW after installing v0.6.9 so WoW reads its updated addon file list. Enable Forever Market Watch on the character selection screen if needed. Open the Auction House and select **Market Watch**. Use `/fmw` to open the same tools away from the Auction House. Click **Reload UI** in the watchlist footer or **Price settings → Companion** and confirm, or use `/reload` to load new hourly prices and history after a sync. This reloads the entire game UI. In Forever Companion, enable **Settings → Alerts → Reload reminders** for an optional desktop notification. **Open dashboard** shows the saved watchlist in Companion.
4. Start hourly monitoring with `python3 fmw.py watch`. Keep that terminal running. It checks immediately, then hourly; a local cache prevents repeat API requests within an hour. For US snapshots, starting the watcher around :25 past the hour is generally useful. The public provider is not guaranteed to publish on that minute.
5. Optional: open the desktop dashboard using `xdg-open "${XDG_STATE_HOME:-$HOME/.local/state}/forever-market-watch/dashboard.html"`. It refreshes the local file every 5 minutes. `python3 fmw.py status` shows its path and last snapshot timestamp.

## In-game commands

- `/fmw` or `/fmw watch`: watchlist with market prices and changes. Opens the Market Watch tab when the Auction House is open.
- `/fmw add` followed by a WoW item link: add the item to the selected group or All Watched. Shift-click an item into the chat input to supply its link.
- `/fmw farm`: configured farming profitability.
- `/fmw transactions`: personal auction purchases and settled sales.
- `/fmw diagnostics` prints a short support line without character, realm, path or item details.
- `/fmw status`: market, tracked items, last scan and snapshot age.
- `/fmw tooltip`: toggle the addon's vendor and market tooltip lines (saved). The **Tooltips** button does the same from the panel.

For a stack of two or more, the standard **Sell Price** line shows the NPC vendor price per item followed by the stack total. Both amounts use WoW's native coin icons, as do the per-item lowest ask and listing median in the **Forever Market Watch** section.

The optional [Disenchanting companion](https://github.com/JimmyMcBride/forever-market-watch-disenchanting)
adds a **Disenchant** tab for evaluating equipment, buyout leads and known crafting recipes. It
uses the same loaded market snapshot through `ForeverMarketWatchAPI` v1.

## Watch groups

Open `/fmw`, then search by an item’s full or partial name. Search includes the local market catalog and compatible companion items. Select **New group** to create an empty tab and use **Add** to watch an item in that tab. Add the same item to other tabs as needed. For an item absent from search, paste a WoW item link into the search field or use `/fmw add` with the link. Each base item has one watch. To change the watched variant, remove the original watch and add the new item link.

In a group, click **Remove** and choose **Group Only** to keep watching the item, **Stop Watching** to remove it from every group and All Watched, or **Cancel** to leave it unchanged. Each item also appears once in **All Watched**. Ungrouped rows have an **Add to group** button. To clear every membership and stop tracking the item, choose **Stop Watching** in All Watched.

Click a column heading to sort by **Item** name, **Lowest ask**, **24h change**, or **Listed / sold**. Listed / sold sorts by days of supply, with the fastest-moving items first on the first click. Click the active heading again to reverse the order. Items with missing values stay at the bottom. The sort preference applies to watch groups and search results and is saved across reloads.

The **Listed / sold** colors in WoW compare snapshot supply with estimated sales over the last 24 hours. Green means up to one day of supply at that pace, yellow up to two, orange up to four, and red more than four or zero estimated sales. Gray means the data is unavailable. Hover the column heading for the scale. Item tooltips use the same colors. Use the snapshot age to judge how current the estimate is.

Your existing `config.json` watch items seed **All Watched** on first use. The companion reads WoW’s saved list after `/reload` or logout and applies it to the dashboard and price alerts. Dashboard membership can update from a cached snapshot. Price alerts require a new snapshot and are sent once per qualifying item move. The companion keeps the last valid list if it cannot identify one saved account list.

## Auction transactions

Open each character’s mailbox after installing. Market Watch automatically imports purchases and settled sale invoices already in the inbox and records new invoices as WoW loads them. If a full mailbox hides older mail, collecting mail lets WoW load the next batch. Purchase invoices and settled sale invoices are read without collecting the mail.

Open **Market Watch → Transactions** to search by item name or known item ID, filter by character, and switch between purchases and sales. The **Recorded** column shows when Market Watch first saved an invoice. Hover a sale to see the sale price, returned deposit, Auction House cut, and payout. The unit price uses the average for multi-unit invoices. An approximation mark indicates rounding to whole copper.

History stays in the local, account-wide `FMWTransactions` SavedVariable. Pending sales, expired auctions and bid refunds are excluded. History starts with invoices available to the addon. The client supplies no stable inbox ID, so Market Watch matches receipts by their contents and expiry and counts separate copies in the same inbox.

## Notifications

On Linux, notifications use `notify-send` when installed and a running desktop notification daemon (e.g. mako or dunst on Hyprland). They are sent only when a watchlisted item has sufficient units near the ask, sufficient inferred volume and a meaningful price move. The first snapshot establishes a baseline. Default thresholds are 20% hourly or crossing 30% daily deviation. Edit `config.json` to change the thresholds.

Optional Discord phone notifications: create a webhook in a private Discord channel, then set the environment variable `FMW_DISCORD_WEBHOOK` to its secret URL in your local shell and run `python3 fmw.py watch`. The companion sends the same market alerts to that webhook. Keep the URL private and out of source control; no credentials are embedded here. Enable that channel's notifications on your phone. Discord delivery has not been live-tested. The existing ChatGPT economy watch is independent; this companion does not configure or duplicate it automatically.

To start at login, configure your desktop's autostart or Hyprland's `exec-once` with the full path to `python3` and `fmw.py watch`. Avoid starting multiple instances. The watcher does not run when the PC is off.

## Farming calculations

`farms.json` is an editable list of profiles. Each profile takes observed average item units per hour and vendor gold/hour. For example, after a 15-minute farming session with 6 sacs and 10 Thick Leather, the projected yields are 24 and 40 units/hour. Put those numbers under `yields_per_hour`. Count only newly looted items; include coin and vendor sales in `vendor_gold_per_hour`, not items already valued at AH prices. Mark `partial` false only after entering a sufficiently complete profile; an unknown/unlisted item automatically makes it partial and unranked. Set `auction_cut` in config (default 5%, verify for your house). Use `sync` to recompute from cached market data when within the API's hourly request interval, then `/reload`.

Example profile (illustrative, not measured):
```json
{"name":"My measured route","yields_per_hour":{"Small Flame Sac":24,"Thick Leather":40},"vendor_gold_per_hour":2.5,"partial":false,"note":"Measured over 15 minutes"}
```

Projected net gold/hour = sum(units/hour × current lowest ask × (1 − AH cut)) + vendor/coin gold/hour. Excludes deposits lost, travel time outside the recorded session, consumable costs, and unsold items. This is a valuation, not guaranteed revenue. Low asks may have limited depth; verify in game before committing to bulk farming or sales. Starter profiles are incomplete; the dragonkin sac estimate is illustrative, not a new measured drop rate. Other routes need measured yields before they can be ranked. Automated in-game loot recording is not implemented in v0.1.

## Price history and methodology

For unwatched items, enable **Settings → General → Market-wide history** in Forever Companion 0.3.0 or newer. This optional archive builds from each US Normal Alliance snapshot after you turn it on. Search by item name or ID, click the item and select **Companion** to see up to seven days of hourly and 90 days of daily prices. Restart WoW after upgrading the addon and use `/reload` after subsequent syncs. Turning the option off deletes the optional archive and preserves watchlist history.

In the Auction House, select the **Market Watch** tab, click an item name, and choose **Check Live Price** in the item detail. Complete listings show the lowest unit buyout, units at that price and check time. For fixed-level materials, an unfiltered exact-name search with one complete, unowned result can update the minimum directly. If the manual item query gets no response after five seconds, Market Watch can request one fresh summary for that item. **AH summary** shows the minimum and total listed quantity. Only full listings support a purchase estimate. Equipment links use available item level and suffix information. **All variants** is general context and cannot supply an exact variant estimate.

Choose **Companion** when matching data is loaded for **24H**, **7D**, **30D**, and **90D** charts. Hover the chart for the exact date and price. The shorter views plot hourly lowest asks. The longer views plot each UTC day's last listed ask. The percentage shows the move between the first and last available quotes in the selected range. Blank stretches have no recorded quote.

Use **Watch** or **Add to group** from the history window. The latest market snapshot supplies recent quotes. The companion downloads longer history for watched items one at a time and caches it. After adding a watch, save it with `/reload` or logout, then reload again after the companion has downloaded its history. On the desktop dashboard, click an item to open the provider's chart. [Auction House TK item history](https://auctionhouse.tk.gg/data/#item-history-at-one-house)

- All quotes are copper **per item** and are displayed as gold/silver/copper.
- Lowest ask is the cheapest listed unit, not a completed transaction; listing median is the quantity-weighted median asking price.
- 1h changes compare adjacent hourly ask slots; unknowns remain unknown. 24h/7d compare the earliest available ask in those windows (can be shorter). Volume is inferred by the provider, not audited sales. Watchlist alerts filter by minimum depth and inferred volume, but cannot eliminate market manipulation.
- The Lua snapshot exports `routeVol24` for crafting planners when 24 hourly volume slots are available. It doubles the lower of the two 12-hour totals so a single busy stretch cannot determine the daily sales estimate.
- The local dashboard has 24h sparklines, and item links open the provider's longer history. `history.csv` and `history.sqlite3` in the state directory accumulate up to 90 days of watchlist snapshots as the companion runs. These are not prefilled with historical data; the API provides a 24h series on first sync.
- Stale (>2h default) or future-dated snapshots are rejected; old addon data is retained and labeled stale. Unknown prices are omitted rather than filled with estimates. An initial API failure leaves the addon empty; no example market data is shipped.
- WoW loads files at startup or `/reload`; the companion never injects code into a running game. Hourly snapshot quotes are for US Normal Alliance. Snapshot prices require a matching region, ruleset and faction house. Vendor prices come from the game and are available independently of the market snapshot.
- Forever interface version 16001 is based on publicly documented 1.60.1. If the addon appears out of date, `/dump select(4, GetBuildInfo())` shows the actual client version. Do not blindly alter interface versions if APIs change.

## Addon integration

[Shared pricing API v1](PRICING_API.md) covers item and variant lookup, history, estimated sales and price change callbacks. The existing snapshot API stays available.

## Validation and status

Run `python3 tools/check.py --tag v0.6.9` on Linux with Python 3.10+ and Lua 5.1. This builds and tests `dist/ForeverMarketWatch-0.6.9.zip` and its SHA-256 sidecar. The standalone ZIP includes only the game addon, empty feed stubs, artwork, license and credits.

Run `FMW_TEST_STANDALONE=1 lua5.1 test_watchlist.lua` for a clean manifest load. Run `lua5.1 test_history.lua --benchmark` for the 30-day history simulation. The other Phase 2 suites are `test_alerts.lua`, `test_api.lua` and `test_companion.lua`.


`python3 -m unittest -v test_fmw` verifies snapshots, watchlist import, grouped dashboard rows, and alerts. `lua5.1 test_tooltip.lua` verifies vendor and market lines, and `lua5.1 test_watchlist.lua` exercises search and group edits against mocked WoW widgets. Run `lua5.1 test_scan.lua`, `lua5.1 test_passive.lua` and `lua5.1 test_pricing.lua` for simulated AH traffic, market isolation and quote selection.

Before release, compare commodity and equipment prices with actual listings in Blizzard and Auctionator. Check default and opt-in scans, interruptions, reloads, alt and neutral-house transitions, saved settings, and large-scan frame times and memory on the Forever client. This is a beta candidate pending live verification. For a Lua error, enable `/console scriptErrors 1`, reload, and capture the error. Auctionator is optional for posting and buying. If both tools show duplicate price lines, `/fmw tooltip` disables ours.

## Sources and attribution

- Market data: Auction House TK, https://auctionhouse.tk.gg/data/ and https://auctionhouse.tk.gg/m/us-2-111 — derived from Blizzard Battle.net API, hourly snapshots. Public API is free, no key, polling at most once per hour per market.
- Forever client interface documentation: https://forevermastery.com/en/guides/install-addons
- WoW addon data refresh architecture: https://github.com/Miaphys/ForeverPrices (reference, not a bundled dependency).

Independent hobby tool; not affiliated with Blizzard Entertainment. World of Warcraft is a trademark of Blizzard Entertainment.
