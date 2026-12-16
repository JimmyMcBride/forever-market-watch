## Forever Market Watch 0.6.5 beta

Install the **ForeverMarketWatch-0.6.5.zip** asset for WoW Forever interface 16001. With the game closed, extract the inner `ForeverMarketWatch` folder to `_forever_/Interface/AddOns/`. Restart the game and type `/fmw`. No desktop software is required.

This build includes manual scan fallback during cooldown, improved item search, stock UI indicators, clearer watch group removal, a confirmed UI reload and privacy-safe support details. Use `/fmw diagnostics` when reporting a bug.

### Known limitations

- A summary scan can show a minimum price without knowing how many units sell at that price. Use **Check Live Price** to request more detail.
- Sale counts are inferred. The optional external feed covers US Normal Alliance. A sync needs a login or UI reload to appear in game.
- A third-party search can interrupt a scan. Wait at the auctioneer for completion.
- Back up the addon and its saved data before upgrading. If you need to roll back, close WoW, pause companion sync and restore your previous matched folder and saved copy.

[Setup and recovery](https://github.com/JimmyMcBride/forever-market-watch/blob/v0.6.5/docs/SUPPORT.md) · [Report an issue](https://github.com/JimmyMcBride/forever-market-watch/issues/new/choose)
