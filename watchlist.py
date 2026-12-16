"""Read the versioned Watchlist.lua bridge without running SavedVariables Lua."""

import re


SAVE_LINE = re.compile(r'^\s*FMWWatchlist\s*=\s*"(1\|[0-9a-f,;]*\|[0-9a-f,;]*)"\s*$', re.MULTILINE)
MAX_SAVE_BYTES = 256 * 1024


def decode(payload):
    version, items, groups = payload.split('|')
    if version != '1':
        raise ValueError('Unknown watchlist version')
    watched = []
    for row in items.split(';') if items else []:
        item_id, name_hex = row.split(',')
        if not item_id.isdecimal() or not 0 <= int(item_id) <= 2147483647:
            raise ValueError('Invalid item ID')
        name = bytes.fromhex(name_hex).decode('utf-8')
        if not name:
            raise ValueError('Missing item name')
        watched.append({'id': int(item_id) or None, 'name': name})

    named_groups = []
    for row in groups.split(';') if groups else []:
        name_hex, *indices = row.split(',')
        name = bytes.fromhex(name_hex).decode('utf-8')
        if not name or any(not i.isdecimal() or not 1 <= int(i) <= len(watched) for i in indices):
            raise ValueError('Invalid watch group')
        named_groups.append({'name': name, 'members': [int(i) - 1 for i in indices]})
    return watched, named_groups


def read_payload(addons):
    """Use a single valid account save without guessing among multiple active lists."""
    root = addons.parent.parent / 'WTF' / 'Account'
    found = []
    for path in root.glob('*/SavedVariables/ForeverMarketWatch.lua'):
        try:
            with path.open('rb') as stream:
                raw = stream.read(MAX_SAVE_BYTES + 1)
            if len(raw) > MAX_SAVE_BYTES:
                continue
            lines = SAVE_LINE.findall(raw.decode('utf-8'))
            if len(lines) != 1:
                continue
            decode(lines[0])
            found.append(lines[0])
        except (OSError, ValueError):
            continue
    return found[0] if len(found) == 1 else None
