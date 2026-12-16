"""Normalize Auction House TK's hourly and daily lowest-ask history."""

import math


def point(stamp, price, earliest, latest):
    if type(stamp) not in (int, float) or not math.isfinite(stamp):
        return None
    if type(price) not in (int, float) or not math.isfinite(price) or price <= 0:
        return None
    seconds = int(stamp / 1000)
    return (seconds, price) if earliest <= seconds <= latest else None


def normalize(raw, item_id, market, snapshot):
    if str(raw['item']['id']) != item_id or raw['house']['key'] != market:
        raise ValueError('History response is for a different item or auction house')
    series = raw['series']
    hourly = [
        sample for stamp, price in zip(series['t'], series['ask'], strict=True)
        if (sample := point(stamp, price, snapshot - 7 * 86400, snapshot))
    ]
    daily = raw.get('daily')
    closes = []
    if daily:
        stamp_index, close_index = (daily['f'].index(field) for field in ('d', 'close'))
        earliest = (snapshot // 86400 - 89) * 86400
        closes = [
            sample for row in daily['rows']
            if (sample := point(row[stamp_index], row[close_index], earliest, snapshot))
        ]
    return {
        'hourly': [list(sample) for sample in sorted(set(hourly))],
        'daily': [list(sample) for sample in sorted(set(closes))],
    }
