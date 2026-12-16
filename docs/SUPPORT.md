# Setup and recovery

## First install

1. Exit WoW. Use the versioned **ForeverMarketWatch** ZIP from [GitHub Releases](https://github.com/JimmyMcBride/forever-market-watch/releases) when available. The GitHub source archive includes developer files and has a different layout.
2. Extract into `World of Warcraft/_forever_/Interface/AddOns/`. Confirm the path ends in `AddOns/ForeverMarketWatch/ForeverMarketWatch.toc`. Avoid a second nested folder or a version suffix.
3. Restart **WoW Forever** and enable **Forever Market Watch** from the AddOns menu. This build targets interface 16001. Type `/fmw`, make a group and paste an item link.
4. Visit an auctioneer, open **Market Watch** and click **Scan AH**. Stay until it finishes. Browse an item to refresh it or choose **Check Live Price**. Hover the result for age and source. The watchlist and local history should survive `/reload`.

## Upgrade or roll back

1. Exit WoW completely so it saves your latest data. Pause desktop sync or quit the watcher. Copy the existing addon folder and each account's `_forever_/WTF/Account/<account>/SavedVariables/ForeverMarketWatch.lua` and matching `.bak` outside the game folder. Keep the previous ZIP if available.
2. For an upgrade, replace just the addon folder with the new version. Leave SavedVariables alone. The ZIP ships empty external data. Run a compatible sync again or restore your trusted matching generated files from backup. Keep only one active watcher.
3. For rollback, first back up the failing version's folder and saves separately. Move its folder out of AddOns and restore the previous known-good folder. If the old version cannot read the saves, restore that version's matched SavedVariables backup with WoW closed. Restoring the older save discards subsequent changes in the active copy. Keep both backups for recovery.
4. Restart WoW. Verify the watchlist, history, settings, mailbox transactions and a fresh browse before resuming a compatible watcher. Do not delete the entire WTF directory.

## Common questions

**Do I need another addon or Python?** No. Local prices, history, groups, chat alerts and transaction records work on their own. Auctionator and Forever Grind are optional.

**Why is a price unknown?** The active market or exact variant may lack a quote. Browse the exact item through a complete result, then check `/fmw status` privately. A stale price is shown for reference. A confirmed empty result displays **No listings**.

**Why is my scan waiting?** Another search can interrupt it. Wait for traffic to settle and retry manually. A summary can fill in a price during the full scan cooldown. Summary results have limited supply details.

**Why are sales or extended history missing?** These features need compatible optional desktop data for US Normal Alliance. Check `/fmw companion` for the loaded time. After successful sync choose **Reload UI** and confirm outside combat and scans. Save a newly watched item with logout or `/reload` before the desktop app reads it. Allow time for item history to download, then reload again. Missing sales data means unknown demand.

**Why is my watchlist empty after an upgrade?** Check the game edition and account. Stop before resetting anything. Recheck your backups with the game closed. If invoices are missing, open the mailbox while the addon is enabled. Expired messages cannot be reconstructed.

**How do I remove it?** Quit the watcher and move the addon folder outside AddOns with WoW closed. Keep your saved data if you might reinstall.

## Report a problem

Use [Issues and beta feedback](https://github.com/JimmyMcBride/forever-market-watch/issues/new/choose). Include the exact steps, what you expected, what happened, operating system, addon version and other auction addons. Type `/fmw diagnostics` and share only that line after reviewing it. It uses fixed labels for market verification, scan state and settings. `/fmw status` can include a realm name.

For a Lua error, enable `/console scriptErrors 1`, reload and reproduce once. Copy the first error and relevant addon line number after removing private details. Turn errors back off with `/console scriptErrors 0`. Never upload SavedVariables, raw exports, dashboards, webhook addresses or full logs. Crop names, chat, account paths and coordinates out of screenshots.
