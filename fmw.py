#!/usr/bin/env python3
"""Read-only WoW Forever market companion. Python 3.10+, standard library only."""
import argparse, csv, html, json, math, os, shutil, sqlite3, subprocess, sys, tempfile, time
from pathlib import Path
from urllib.request import Request, urlopen
from urllib.error import HTTPError
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parent
KEY = 'us-2-111'
URL = 'https://auctionhouse.tk.gg/api/m/' + KEY
SOURCE = 'https://auctionhouse.tk.gg/m/' + KEY
STATE = Path(os.getenv('XDG_STATE_HOME', Path.home()/'.local/state'))/'forever-market-watch'

def atomic(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile('w', encoding='utf-8', dir=path.parent, delete=False) as f:
        tmp=Path(f.name); f.write(text)
    try: os.replace(tmp,path)
    finally: tmp.unlink(missing_ok=True)

def load(path, default=None):
    if path.exists(): return json.loads(path.read_text(encoding='utf-8'))
    return default

def fetch():
    req=Request(URL, headers={'User-Agent':'ForeverMarketWatch/0.1 personal addon','Accept':'application/json'})
    with urlopen(req, timeout=45) as res: return json.load(res)

def number(x):
    return isinstance(x,(int,float)) and not isinstance(x,bool) and math.isfinite(x)

def positive(x): return number(x) and x>0

def change(new, old): return round((new/old-1)*100,1) if positive(new) and positive(old) else None

def normalize(raw):
    house=raw['house']
    if house['key']!=KEY or house['region']!='us' or house['faction']!='alliance' or house['grp']!=2 or house['house']!=111:
        raise ValueError('Wrong auction house; refusing to publish')
    if not positive(raw.get('t')) or not raw.get('items'): raise ValueError('Empty market snapshot')
    fields=raw['f']
    if not {'ask','median','listed','vol24','depth5','open24','open7d'}.issubset(fields): raise ValueError('Missing expected API fields')
    items={}
    for src in raw['items']:
        o=dict(zip(fields,src['o'])); iid=str(int(src['id']))
        if not positive(o.get('ask')): continue
        series=[x if positive(x) else None for x in src.get('s',[])][-24:]
        # Series is oldest first, with null gaps. Only compare adjacent slots.
        prev=series[-2] if len(series)>=2 else None
        items[iid]={'name':src.get('name') or 'Item '+iid,'ask':o['ask'],'median':o.get('median'),'listed':o.get('listed'),'depth5':o.get('depth5'),'vol24':o.get('vol24'),'sure24':o.get('sure24'),'flowHours':o.get('flowHours'),'sell':src.get('sell'),'change1':change(o['ask'],prev),'change24':change(o['ask'],o.get('open24')),'change7':change(o['ask'],o.get('open7d')),'series':series}
    if not items: raise ValueError('No valid market prices')
    return {'snapshot':int(raw['t']/1000),'market':'US Normal Alliance','items':items}

def lookup(items):
    names={}
    for i,x in items.items(): names.setdefault(x['name'].casefold(),[]).append(i)
    def get(name):
        if str(name) in items: return str(name)
        matches=names.get(str(name).casefold(),[])
        return matches[0] if len(matches)==1 else None
    return get

def enrich(data,cfg,farms):
    items=data['items']; get=lookup(items)
    data['watch']=list(dict.fromkeys(i for n in cfg['watch'] if (i:=get(n))))
    data['missing_watch']=[n for n in cfg['watch'] if not get(n)]
    result=[]
    for f in farms:
        gross=0; missing=[]; yields=f.get('yields_per_hour',{})
        for n,q in yields.items():
            if not number(q) or q<0: raise ValueError('Invalid farm yield: '+str(n))
            i=get(n)
            if q==0: continue
            if not i: missing.append(n); continue
            gross+=q*items[i]['ask']
        vendor=f.get('vendor_gold_per_hour',0)
        if not number(vendor) or vendor<0: raise ValueError('Invalid vendor gold')
        net=round(gross*(1-cfg['auction_cut'])+vendor*10000)
        partial=bool(f.get('partial') or missing or not yields)
        result.append({'name':f['name'],'net':net if yields or vendor else None,'partial':partial,'note':f.get('note','')+(' Missing quotes: '+', '.join(missing) if missing else '')})
    data['farms']=sorted(result,key=lambda f:(f['partial'],-(f['net'] or 0)))
    return data

def lua(v):
    if v is None: return 'nil'
    if isinstance(v,bool): return 'true' if v else 'false'
    if isinstance(v,str):
        # UTF-8 preserved; numeric escapes for ASCII controls, safe Lua 5.1 literals.
        return '"'+''.join('\\'+c if c in '\\"' else '\\%03d'%ord(c) if ord(c)<32 or ord(c)==127 else c for c in v)+'"'
    if number(v): return str(v)
    if isinstance(v,list): return '{'+','.join(lua(x) for x in v)+'}'
    if isinstance(v,dict): return '{'+','.join('['+lua(int(k) if isinstance(k,str) and k.isdecimal() else k)+']='+lua(x) for k,x in v.items() if x is not None)+'}'
    raise TypeError(type(v))

def write_addon(addon,data):
    # Sparse historical arrays aren't needed in game. Keep full series for desktop.
    compact={**data,'items':{i:{k:v for k,v in x.items() if k!='series'} for i,x in data['items'].items()},'watch':[int(i) for i in data['watch']]}
    atomic(addon/'MarketData.lua','-- Auto-generated, do not edit.\nFMWData = '+lua(compact)+'\n')

def money(n):
    if not number(n): return '—'
    n=round(n); return f'{n//10000}g {n//100%100:02d}s {n%100:02d}c'

def fmtpct(n): return f'{n:+.1f}%' if number(n) else '—'

def alerts(data,cfg,previous):
    if not previous or data['snapshot']<=previous['snapshot']: return []
    out=[]
    for i in data['watch']:
        x=data['items'][i]; p=previous['items'].get(i,{})
        if not number(x.get('depth5')) or x['depth5']<cfg['min_depth5'] or not number(x.get('vol24')) or x['vol24']<cfg['min_inferred_sales24']: continue
        h=x['change1']; d=x['change24']; prior=p.get('change24')
        # Hourly moves or entry into a daily deviation band, not daily repeats.
        hit=number(h) and abs(h)>=cfg['alert_hourly_pct']
        day=number(d) and abs(d)>=cfg['alert_daily_pct'] and (not number(prior) or abs(prior)<cfg['alert_daily_pct'] or prior*d<0)
        if not (hit or day): continue
        move=h if hit else d
        action='SELL / review farm' if move>0 else 'BUY / review stockpile'
        out.append(f"{x['name']}: {money(x['ask'])} ({fmtpct(move)} {'1h' if hit else '24h'}), {action}; {x['listed']} listed")
    return out

def notify(lines,cfg):
    if not lines: return
    message='\n'.join(lines[:10]); title='Forever Market Watch · US Normal Alliance'
    print(title+'\n'+message)
    if cfg.get('desktop_notifications') and shutil.which('notify-send'):
        try: subprocess.run(['notify-send',title,message],check=True,timeout=10)
        except (subprocess.SubprocessError,OSError) as e: print('Desktop notification failed:',e,file=sys.stderr)
    webhook=os.getenv('FMW_DISCORD_WEBHOOK')
    if webhook:
        # Never send data to an arbitrary URL supplied as a webhook.
        if not webhook.startswith('https://discord.com/api/webhooks/'):
            print('Discord webhook must use https://discord.com/api/webhooks/',file=sys.stderr); return
        try:
            req=Request(webhook,data=json.dumps({'content':(title+'\n'+message)[:1900],'allowed_mentions':{'parse':[]}}).encode(),headers={'Content-Type':'application/json','User-Agent':'ForeverMarketWatch/0.1'})
            with urlopen(req,timeout=15): pass
        except Exception: print('Discord delivery failed; check webhook configuration.',file=sys.stderr)

def dashboard(data,path):
    esc=lambda x:html.escape(str(x))
    ts=datetime.fromtimestamp(data['snapshot'],timezone.utc).isoformat(timespec='minutes')
    def spark(s):
        valid=[x for x in s if positive(x)]
        if len(valid)<2: return '—'
        lo,hi=min(valid),max(valid); points=[]; segs=[]
        for n,x in enumerate(s):
            if not positive(x):
                if points: segs.append(points); points=[]
                continue
            points.append(f'{n*130/max(1,len(s)-1):.1f},{32-(x-lo)*27/max(1,hi-lo):.1f}')
        if points: segs.append(points)
        return '<svg viewBox="0 0 132 36" width="132" height="36" aria-label="24-hour ask price trend">'+''.join('<polyline fill="none" stroke="#60a5fa" stroke-width="2" points="'+' '.join(p)+'"/>' for p in segs)+'</svg>'
    rows=[]
    for i in data['watch']:
        x=data['items'][i]
        cells=[f'<a href="{SOURCE}/{i}">{esc(x["name"])}</a>',money(x['ask']),money(x['median']),fmtpct(x['change1']),fmtpct(x['change24']),fmtpct(x['change7']),esc(x['listed']),esc(x['vol24']) if x['vol24'] is not None else '—',spark(x['series'])]
        rows.append('<tr>'+''.join('<td>'+c+'</td>' for c in cells)+'</tr>')
    farms=''.join('<tr><td>'+esc(f['name'])+'</td><td>'+money(f['net'])+'</td><td>'+('Partial / unranked' if f['partial'] else 'Complete')+'</td><td>'+esc(f['note'])+'</td></tr>' for f in data['farms'])
    page='''<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="refresh" content="300"><title>Forever Market Watch</title><style>body{background:#101722;color:#e4eaf3;font:15px system-ui;margin:30px auto;max-width:1200px;padding:0 16px}h1{font-size:32px}h2{margin-top:32px}a{color:#8cc8ff}table{border-collapse:collapse;width:100%;background:#182433}td,th{padding:10px;text-align:left;border-bottom:1px solid #344153}th{color:#a4b6ca}small,p{color:#a4b6ca}.scroll{overflow:auto}.warning{color:#fbbf24}</style><h1>Forever Market Watch</h1>'''
    page+=f'<p>US Normal · Alliance | Snapshot UTC: {esc(ts)} | <span id="age"></span></p><p>Data: <a href="{SOURCE}">Auction House TK</a> / Blizzard Battle.net API. Prices per unit; sales inferred, not guaranteed.</p><h2>Watchlist</h2><div class="scroll"><table><thead><tr>'+''.join('<th>'+s+'</th>' for s in ['Item','Lowest ask','Median','1h','24h*','7d*','Listed','24h inferred sales','24h ask history'])+'</tr></thead><tbody>'+''.join(rows)+'</tbody></table></div>'
    page+='<p>* Compared with earliest available ask in the stated window, not necessarily a complete window.</p><p>Missing/unlisted watch items: '+esc(', '.join(data['missing_watch']) or 'None')+'</p><h2>Farm profitability</h2><p>Projected at latest lowest ask after configured AH cut + vendor gold. Excludes expenses and unsold inventory. Partial farms are unranked.</p><div class="scroll"><table><thead><tr><th>Farm</th><th>Net gold/hour</th><th>Status</th><th>Notes</th></tr></thead><tbody>'+farms+'</tbody></table></div>'
    page+=f'<script>const m=Math.max(0,Math.floor((Date.now()/1000-{data["snapshot"]})/60));const a=document.getElementById("age");a.textContent=m+" minutes old"+(m>120?" — STALE":"");if(m>120)a.className="warning";</script></html>'
    atomic(path,page)

def record_history(data, path):
    """Persistent per-hour watchlist prices, no duplicate snapshots."""
    path.parent.mkdir(parents=True,exist_ok=True)
    with sqlite3.connect(path) as db:
        db.execute("CREATE TABLE IF NOT EXISTS quotes (snapshot INTEGER, item_id INTEGER, name TEXT, ask INTEGER, median INTEGER, listed INTEGER, inferred_sales24 INTEGER, PRIMARY KEY(snapshot,item_id))")
        db.executemany("INSERT OR IGNORE INTO quotes VALUES (?,?,?,?,?,?,?)",[(data['snapshot'],int(i),x['name'],x['ask'],x['median'],x['listed'],x['vol24']) for i in data['watch'] for x in [data['items'][i]]])
        db.execute("DELETE FROM quotes WHERE snapshot < ?",(data['snapshot']-90*86400,))
        rows=db.execute("SELECT * FROM quotes ORDER BY snapshot,item_id").fetchall()
    import io
    out=io.StringIO(); writer=csv.writer(out); writer.writerow(['snapshot_utc','item_id','name','ask_copper','median_copper','listed_units','inferred_sales24'])
    for row in rows: writer.writerow([datetime.fromtimestamp(row[0],timezone.utc).isoformat(),*row[1:]])
    atomic(path.with_suffix('.csv'),out.getvalue())

def main():
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('command',choices=['install','sync','watch','status']); p.add_argument('--addons',type=Path,help='Exact _forever_/Interface/AddOns directory'); a=p.parse_args()
    settings=load(STATE/'settings.json',{})
    dest=a.addons or (Path(settings['addons']) if 'addons' in settings else None)
    if not dest or not dest.is_dir() or dest.name!='AddOns': p.error('Supply --addons /path/to/_forever_/Interface/AddOns')
    dest=dest.resolve(); addon=dest/'ForeverMarketWatch'
    if a.command=='install':
        addon.mkdir(exist_ok=True)
        for f in (ROOT/'ForeverMarketWatch').iterdir():
            if f.name=='MarketData.lua' and (addon/f.name).exists(): continue
            shutil.copy2(f,addon/f.name)
        atomic(STATE/'settings.json',json.dumps({'addons':str(dest)}))
        print('Installed:',addon,'\nNext: python3 fmw.py sync'); return
    if not (addon/'ForeverMarketWatch.toc').is_file(): p.error('Run install first')
    if a.command=='status':
        prev=load(STATE/'latest.json',{}); print('Snapshot:',datetime.fromtimestamp(prev['snapshot'],timezone.utc).isoformat() if prev else 'none','\nDashboard:',STATE/'dashboard.html'); return
    cfg=load(ROOT/'config.json'); farms=load(ROOT/'farms.json')
    if not 0<=cfg['auction_cut']<=1: raise ValueError('auction_cut must be between 0 and 1')
    def sync():
        previous=load(STATE/'latest.json')
        # API asks for at most hourly polling; reuse cache within one hour.
        last=load(STATE/'last_request.json',{}).get('time',0)
        if time.time()-last<3600:
            if previous:
                data=enrich(previous,cfg,farms); write_addon(addon,data); dashboard(data,STATE/'dashboard.html'); print('Reused cached snapshot; API request limited to once per hour.')
            else: print('No cached data; retry after one hour.')
            return
        atomic(STATE/'last_request.json',json.dumps({'time':time.time()}))
        data=enrich(normalize(fetch()),cfg,farms)
        if data['snapshot']>time.time()+300 or time.time()-data['snapshot']>cfg['max_snapshot_age_minutes']*60: raise ValueError('Source snapshot stale or future dated; retained previous files')
        if previous and data['snapshot']<previous['snapshot']: raise ValueError('Source snapshot older than cached snapshot')
        messages=alerts(data,cfg,previous)
        write_addon(addon,data); dashboard(data,STATE/'dashboard.html'); atomic(STATE/'latest.json',json.dumps(data,ensure_ascii=False)); record_history(data,STATE/'history.sqlite3')
        print('Updated',len(data['items']),'items | /reload in WoW |',STATE/'dashboard.html')
        if not previous or data['snapshot']>previous['snapshot']:
            if messages: notify(messages,cfg)
            else: print('No significant watchlist changes.')
    if a.command=='sync': sync()
    else:
        while True:
            try: sync()
            except Exception as e: print('Sync failed; prior data retained where possible:',e,file=sys.stderr,flush=True)
            time.sleep(3600)

if __name__=='__main__':
    try: main()
    except (ValueError,KeyError,OSError,HTTPError) as e: sys.exit('FMW: '+str(e))
