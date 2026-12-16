# Forever Market Watch pricing API v1

For optional integrations, list `ForeverMarketWatch` under `OptionalDeps` and check the API at `PLAYER_LOGIN`. Existing users of `ForeverMarketWatchAPI.GetMarketSnapshot()` can continue using the companion-only snapshot. The nested pricing interface has its own version.

```lua
local prices = ForeverMarketWatchAPI and ForeverMarketWatchAPI.Pricing
if not prices or prices.version ~= 1 then return end

local function refresh()
    local q = prices.GetPrice(13463)
    if q and q.verified and q.ask and not q.allVariants then
        print("Unit buyout in copper", q.ask, q.source)
    end
end
local unsubscribe = prices.Subscribe(function(reason, id)
    if not id or id == 13463 then refresh() end
end)
refresh()
-- Call unsubscribe() when your consumer stops tracking.
```

## Lookup

`GetPrice(itemID, variant)` returns a detached table for the current market. Pass a positive numeric item ID. Omit the variant for the base item or supply a matching item link or auction ItemKey. Use exact identifiers for equipment. Invalid input returns `nil, reason`. Unavailable metrics are nil. A reported zero sales estimate is meaningful.

| Fields | Meaning |
| --- | --- |
| `market`, `marketLabel`, `verified` | Opaque market key, display label and persistence eligibility. Unverified quotes are session-only. |
| `ask`, `lastKnown`, `empty`, `allVariants` | Current unit buyout in copper, possibly fractional for a stack. Stale and empty results omit ask. Last known can include the current value. A broad equipment quote cannot value a specific variant. |
| `checked`, `source`, `status`, `stale` | Original Unix seconds, search / scan / snapshot, Fresh / Aging / Stale / Unknown and expiry flag. Read again before acting since prices age offline. |
| `quantity`, `total`, `nextPrice`, `nextUnits` | Units at the minimum, total listed units, next unit price and units there, all from the same observation. These describe historical supply when stale. |
| `stack`, `stackCost`, `ownershipUnknown`, `gap`, `limited` | Smallest required stack at the minimum, its total cost when greater than one unit, ownership uncertainty and enabled warning flags. |
| `average`, `averageWindow`, `averageSamples`, `averageSource` | Arithmetic mean of priced hourly observations within 86,400 seconds. Uses local history, falling back to companion only when local observations are absent. Empty buckets have no price. A single sample is possible. |
| `sales24h`, `snapshotTime`, `snapshotStale` | Companion-only estimated sales for the prior day, its snapshot timestamp and age flag. No sales are inferred from local listings. |

## History and callbacks

`GetHistory(itemID, variant, days, source)` returns an ascending detached list of points with `checked`, `price`, `source` and optional `empty`. Defaults are one day and `"local"`. Local ranges are 1 day hourly and 7 or 30 days daily for watches. `"companion"` supports 1 or 7 days hourly and 30 or 90 days daily ending at the loaded snapshot. Empty history returns an empty list. Invalid ranges return `nil, reason`. Gaps are unobserved periods.

`Subscribe(callback)` returns an unsubscribe function. The callback receives `reason, itemID, market` after a change. A search sends the affected base ID once. A scan sends nil because missing listings can affect other items. Ready, market and pricing settings changes also send nil. Reason strings are `ready`, `market`, `settings`, `scan` and `search`. Subscribe once and perform an initial lookup. Time passing alone does not emit events. Read history on demand after retention changes. No lookup starts an auction request.
