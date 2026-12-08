import unittest, tempfile, time, json, sqlite3
from pathlib import Path
import fmw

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
    def test_files(self):
        data=self.enriched()
        with tempfile.TemporaryDirectory() as d:
            p=Path(d); fmw.write_addon(p,data); fmw.dashboard(data,p/'dashboard.html'); fmw.record_history(data,p/'history.sqlite3'); fmw.record_history(data,p/'history.sqlite3')
            self.assertIn('[4402]',(p/'MarketData.lua').read_text()); self.assertIn('Small Flame Sac',(p/'dashboard.html').read_text()); self.assertIn('inferred_sales24',(p/'history.csv').read_text())
            with sqlite3.connect(p/'history.sqlite3') as db: self.assertEqual(db.execute('SELECT COUNT(*) FROM quotes').fetchone()[0],1)
    def test_lua_escape(self): self.assertEqual(fmw.lua('a"\\\n'), '"a\\"\\\\\\010"')
if __name__=='__main__': unittest.main()
