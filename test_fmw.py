import unittest, tempfile, time, json, sqlite3
from pathlib import Path
from unittest.mock import patch
import fmw
import price_history
import watchlist

class MarketTests(unittest.TestCase):
    def fixture(self,price=1500,stamp=1000000):
        return {'house':{'key':'us-2-111','region':'us','faction':'alliance','grp':2,'house':111},'t':stamp*1000,'f':['listed','ask','open24','vol24','depth5','median','open7d'], 'items':[{'id':4402,'name':'Small Flame Sac','o':[100,price,1000,200,20,1600,800],'s':[1000,price]}]}
    def config(self): return {'watch':['Small Flame Sac','missing'],'auction_cut':.05,'alert_hourly_pct':20,'alert_daily_pct':30,'min_depth5':5,'min_inferred_sales24':20}
    def enriched(self,price=1500,stamp=1000000):
        return fmw.enrich(fmw.normalize(self.fixture(price,stamp)),self.config(),[{'name':'Measured test','yields_per_hour':{'Small Flame Sac':10},'vendor_gold_per_hour':1},{'name':'Incomplete','yields_per_hour':{'unknown':10}}])
    def test_schema_and_changes(self):
        x=self.enriched()['items']['4402']; self.assertEqual(x['ask'],1500); self.assertEqual(x['change1'],50); self.assertEqual(x['change7'],87.5)
    def test_wrong_house(self):
        f=self.fixture(); f['house']['faction']='horde'
        with self.assertRaises(ValueError): fmw.normalize(f)
    def test_farm(self):
        data=self.enriched(); self.assertEqual(data['farms'][0]['net'],24250); self.assertTrue(data['farms'][1]['partial']); self.assertEqual(data['missing_watch'],['missing'])
    def test_alert(self):
        old=self.enriched(1000,999000); new=self.enriched(); self.assertEqual(len(fmw.alerts(new,self.config(),old)),1); self.assertEqual(fmw.alerts(new,self.config(),new),[]); self.assertEqual(fmw.alerts(new,self.config(),None),[])
        new['items']['4402']['depth5']=1; self.assertEqual(fmw.alerts(new,self.config(),old),[])
    def test_missing_hour(self):
        raw=self.fixture(); raw['items'][0]['s']=[1000,None,1500]; self.assertIsNone(fmw.normalize(raw)['items']['4402']['change1'])
    def test_route_volume_uses_the_slower_half_day(self):
        raw = self.fixture()
        for hourly, expected in (
            ([1] * 12 + [2] * 12, 24),
            ([0] * 12 + [2] * 12, 0),
            ([1] * 11 + [None] + [2] * 12, 22),
            ([1] * 23, None),
        ):
            with self.subTest(hourly=hourly):
                raw['items'][0]['v'] = hourly
                self.assertEqual(fmw.normalize(raw)['items']['4402']['routeVol24'], expected)
    def test_files(self):
        data=self.enriched()
        with tempfile.TemporaryDirectory() as d:
            p=Path(d); fmw.write_addon(p,data); fmw.dashboard(data,p/'dashboard.html'); fmw.record_history(data,p/'history.sqlite3'); fmw.record_history(data,p/'history.sqlite3')
            self.assertIn('["formatVersion"]=1', (p / 'MarketData.lua').read_text())
            self.assertIn('[4402]',(p/'MarketData.lua').read_text()); self.assertIn('Small Flame Sac',(p/'dashboard.html').read_text()); self.assertIn('inferred_sales24',(p/'history.csv').read_text())
            with sqlite3.connect(p/'history.sqlite3') as db: self.assertEqual(db.execute('SELECT COUNT(*) FROM quotes').fetchone()[0],1)
    def test_lua_escape(self): self.assertEqual(fmw.lua('a"\\\n'), '"a\\"\\\\\\010"')

    def test_shared_groups_and_missing_quotes(self):
        payload = '1|4402,536163;9999,526563697065|52616964,1,2;4865726273,1'
        data = fmw.enrich(self.enriched(), self.config(), [], watchlist.decode(payload))
        self.assertEqual(data['watch'], ['4402'])
        self.assertEqual(data['watch_rows'][0]['groups'], [1, 2])
        self.assertEqual(data['missing_watch'], ['Recipe'])
        self.assertEqual(data['watch_groups'], ['Raid', 'Herbs'])
        self.assertEqual(len(fmw.alerts(data, self.config(), self.enriched(1000, 999000))), 1)
        with tempfile.TemporaryDirectory() as directory:
            page = Path(directory) / 'dashboard.html'
            fmw.dashboard(data, page)
            result = page.read_text()
            self.assertEqual(result.count('Small Flame Sac</a>'), 1)
            self.assertIn('data-groups="1 2"', result)
            self.assertIn('No current listing', result)
            self.assertIn('<option value="2">Herbs</option>', result)

    def test_catalog_retains_out_of_stock_item_names(self):
        old = self.enriched()
        old['catalog'] = {'9999': 'Recipe'}
        new = self.enriched()
        fmw.merge_catalog(new, old)
        self.assertEqual(new['catalog']['9999'], 'Recipe')
        self.assertEqual(new['catalog']['4402'], 'Small Flame Sac')
        seeded = fmw.enrich(new, self.config(), [])['watch_seed']
        self.assertEqual(seeded, [{'id': 4402, 'name': 'Small Flame Sac'}, {'id': None, 'name': 'missing'}])

    def test_saved_edits_refresh_dashboard_without_fetching_or_sending_alerts(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            state = root / 'state'
            addons = root / '_forever_' / 'Interface' / 'AddOns'
            addon = addons / 'ForeverMarketWatch'
            path = root / '_forever_' / 'WTF' / 'Account' / 'Test' / 'SavedVariables' / 'ForeverMarketWatch.lua'
            path.parent.mkdir(parents=True)
            payload = '1|4402,536163|52616964,1;4865726273,1'
            path.write_text(f'FMWSettings = {{["tooltips"] = true}}\nFMWWatchlist = "{payload}"\n')
            fmw.atomic(state / 'latest.json', json.dumps(self.enriched()))
            fmw.atomic(state / 'last_request.json', json.dumps({'time': time.time()}))

            with patch.object(fmw, 'STATE', state), patch.object(fmw, 'fetch') as fetch, patch.object(fmw, 'notify') as notify:
                self.assertEqual(fmw.saved_watchlist(addons), payload)
                fmw.sync(addon, self.config(), [], payload, refresh_cached=True)
                dashboard = state / 'dashboard.html'
                self.assertIn('data-groups="1 2"', dashboard.read_text())
                path.write_text('FMWWatchlist = "1|4402,536163|52616964,2"\n')
                self.assertEqual(fmw.saved_watchlist(addons), payload)
                path.write_text('FMWWatchlist = "1||"\n')
                empty = fmw.saved_watchlist(addons)
                self.assertEqual(watchlist.decode(empty), ([], []))
                fmw.sync(addon, self.config(), [], empty, refresh_cached=True)
                self.assertNotIn('Small Flame Sac</a>', dashboard.read_text())
                fetch.assert_not_called()
                notify.assert_not_called()

    def test_normalize_hourly_asks_and_daily_closes(self):
        snapshot = 100 * 86400
        raw = {
            'house': {'key': fmw.KEY}, 'item': {'id': 4402},
            'series': {'t': [(snapshot - 3600 * step) * 1000 for step in (3, 2, 1, 0, -1)],
                       'ask': [900, None, 850, 820, 10000]},
            'daily': {'f': ['d', 'high', 'close'],
                      'rows': [[20 * 86400000, 99, 300], [99 * 86400000, 5000, 850],
                               [2 * 86400000, 900, 800]]},
        }
        history = price_history.normalize(raw, '4402', fmw.KEY, snapshot)
        self.assertEqual(history['hourly'], [[snapshot - 10800, 900], [snapshot - 3600, 850], [snapshot, 820]])
        self.assertEqual(history['daily'], [[20 * 86400, 300], [99 * 86400, 850]])
        with self.assertRaises(ValueError):
            price_history.normalize(raw, '4403', fmw.KEY, snapshot)

    def test_history_backfill_is_watched_and_paced(self):
        data = self.enriched()
        data['watch_rows'] = [{'id': '4402'}, {'id': None}, {'id': '9900'}]
        now = 1000000
        history = {'hourly': [[now, 230]], 'daily': []}
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            with patch.object(fmw, 'STATE', root / 'state'), patch.object(fmw, 'fetch_history', return_value=history) as fetch:
                with patch.object(fmw.time, 'time', return_value=now):
                    fmw.refresh_item_history(root / 'addon', data, publish=True)
                    fmw.refresh_item_history(root / 'addon', data)
                self.assertEqual(fetch.call_count, 1)
                with patch.object(fmw.time, 'time', return_value=now + fmw.HISTORY_REQUEST_INTERVAL):
                    fmw.refresh_item_history(root / 'addon', data)
                    self.assertEqual(fetch.call_count, 2)
                    data['watch_rows'] = [{'id': '9900'}]
                    fmw.refresh_item_history(root / 'addon', data, publish=True)
                self.assertEqual([call.args[0] for call in fetch.call_args_list], ['4402', '9900'])
                installed = (root / 'addon' / 'PriceHistoryData.lua').read_text()
                self.assertIn('["formatVersion"]=1', installed)
                self.assertIn('["market"]="US Normal Alliance"', installed)
                self.assertIn('[9900]', installed)
                self.assertNotIn('[4402]', installed)

if __name__=='__main__': unittest.main()
