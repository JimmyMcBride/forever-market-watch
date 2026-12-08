# Forever Market Watch — v0.1.0 (early alpha)

US Normal Alliance only (Auction House TK market `us-2-111`, house 111, group 2).
Read-only, Linux-first, Python 3.10+ standard library. No Battle.net login, no manual AH scans, no game automation or memory access.

## Quick start

1. Extract this archive to a permanent location, e.g. `~/Apps/forever-market-watch`.
2. In that directory, install into the real WoW Forever AddOns folder:
   ```sh
   python3 fmw.py install --addons '/actual/path/World of Warcraft/_forever_/Interface/AddOns'
   python3 fmw.py sync
   ```
   Replace the quoted path with your actual path. If WoW is installed using Wine/Lutris/Bottles, find the folder inside its prefix. Do not point at `_retail_` or `_classic_`.
3. Restart WoW for the first install if the addon isn't listed; enable Forever Market Watch on the character selection screen. Log in or `/reload` after new data is downloaded. Use `/fmw`.
4. Start hourly monitoring with `python3 fmw.py watch`. Keep that terminal running. It checks immediately, then hourly; a local cache prevents repeat API requests within an hour. For US snapshots, starting the watcher around :25 past the hour is generally useful. The public provider is not guaranteed to publish on that minute.
5. Optional: open the desktop dashboard using `xdg-open "${XDG_STATE_HOME:-$HOME/.local/state}/forever-market-watch/dashboard.html"`. It refreshes the local file every 5 minutes. `python3 fmw.py status` shows its path and last snapshot timestamp.

Commands:
- `/fmw` or `/fmw watch`: watchlist with market prices and changes.
- `/fmw farm`: configured farming profitability.
- `/fmw status`: source and snapshot age.
- `/fmw tooltip`: toggle market tooltip lines (saved).

## Notifications

On Linux, notifications use `notify-send` when installed and a running desktop notification daemon (e.g. mako or dunst on Hyprland). They are sent only when a watchlisted item has sufficient units near the ask, sufficient inferred volume and a meaningful price move. First snapshot establishes a baseline. Default thresholds are 20% hourly or crossing 30% daily deviation. Edit `config.json` for your preferences. Watchlist items are exact names (case-insensitive) or numeric item IDs. Missing/ambiguous names are not priced.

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

- All quotes are copper **per item** and are displayed as gold/silver/copper.
- Lowest ask is the cheapest listed unit, not a completed transaction; listing median is the quantity-weighted median asking price.
- 1h changes compare adjacent hourly ask slots; unknowns remain unknown. 24h/7d compare the earliest available ask in those windows (can be shorter). Volume is inferred by the provider, not audited sales. Watchlist alerts filter by minimum depth and inferred volume, but cannot eliminate market manipulation.
- The local dashboard has 24h sparklines, and item links open the provider's longer history. `history.csv` and `history.sqlite3` in the state directory accumulate up to 90 days of watchlist snapshots as the companion runs. These are not prefilled with historical data; the API provides a 24h series on first sync.
- Stale (>2h default) or future-dated snapshots are rejected; old addon data is retained and labeled stale. Unknown prices are omitted rather than filled with estimates. An initial API failure leaves the addon empty; no example market data is shipped.
- WoW loads files at startup or `/reload`; the companion never injects code into a running game. In-game display is locked to US Normal Alliance (the tooltip suppresses non-Alliance characters), but it does not auto-detect region/ruleset. Do not use its quotes on other markets.
- Forever interface version 16001 is based on publicly documented 1.60.1. If the addon appears out of date, `/dump select(4, GetBuildInfo())` shows the actual client version. Do not blindly alter interface versions if APIs change.

## Validation and status

`python3 -m unittest -v test_fmw` runs the seven synthetic-data tests. Python tests, Lua syntax checks using Lua 5.4, and disposable-path installation passed during packaging. Actual live API requests could not be executed in the packaging environment (DNS unavailable); WoW runtime tooltip hooks, desktop and Discord delivery have not been verified. Treat this as an early alpha. For a Lua error, enable `/console scriptErrors 1`, reload, and capture the error. Keep Auctionator installed for posting and buying. If both tools show duplicate price lines, `/fmw tooltip` disables ours.

## Sources and attribution

- Market data: Auction House TK, https://auctionhouse.tk.gg/data/ and https://auctionhouse.tk.gg/m/us-2-111 — derived from Blizzard Battle.net API, hourly snapshots. Public API is free, no key, polling at most once per hour per market.
- Forever client interface documentation: https://forevermastery.com/en/guides/install-addons
- WoW addon data refresh architecture: https://github.com/Miaphys/ForeverPrices (reference, not a bundled dependency).

Independent hobby tool; not affiliated with Blizzard Entertainment. World of Warcraft is a trademark of Blizzard Entertainment.
