## Forever Market Watch 0.6.9 beta

Install the **ForeverMarketWatch-0.6.9.zip** asset for WoW Forever interface 16001. With the game closed, extract the inner `ForeverMarketWatch` folder to `_forever_/Interface/AddOns/`. Restart the game and type `/fmw`. No desktop software is required.

Loot Advisor now lives under `/fmw settings` → **Loot Advisor**. Upgrade Grind to 0.5.1 if installed. Restart WoW with both addons enabled to import existing settings.

Use **Watchlist → Vendor deals** to compare auction buyouts with vendor prices. In Forever Companion 0.3.0, enable **Settings → General → Market-wide history** to build charts for unwatched items. This option starts off. Restart WoW to load the new file. Watchlist search also accepts Shift-clicked bag items and aging prices now use orange.

### Known limitations

- A summary scan can show a minimum price without knowing how many units sell at that price. Use **Check Live Price** to request more detail.
- Sale counts are inferred. The optional external feed covers US Normal Alliance. A sync needs a login or UI reload to appear in game.
- A third-party search can interrupt a scan. Wait at the auctioneer for completion.
- Back up the addon and its saved data before upgrading. If you need to roll back, close WoW, pause companion sync and restore your previous matched folder and saved copy.

[Setup and recovery](https://github.com/JimmyMcBride/forever-market-watch/blob/v0.6.9/docs/SUPPORT.md) · [Report an issue](https://github.com/JimmyMcBride/forever-market-watch/issues/new/choose)
