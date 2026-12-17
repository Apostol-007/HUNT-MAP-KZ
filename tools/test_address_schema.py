import sqlite3
import unittest
from build_address_index import SCHEMA,record

class AddressSchemaTests(unittest.TestCase):
    def test_search_and_spatial_index(self):
        db=sqlite3.connect(":memory:")
        db.executescript(SCHEMA)
        rows=[record({"addr:street":"Абая","addr:housenumber":"12А","addr:city":"Алматы"},43.24,76.91),
              record({"name":"Алматы","place":"city","name:kk":"Алматы"},43.25,76.92)]
        db.executemany("INSERT INTO addresses(name,address,house,lat,lon,kind) VALUES(?,?,?,?,?,?)",rows)
        db.execute("INSERT INTO address_fts(address_fts) VALUES('rebuild')")
        db.execute("INSERT INTO address_rtree SELECT id,lat,lat,lon,lon FROM addresses")
        found=db.execute("SELECT a.house FROM address_fts JOIN addresses a ON a.id=address_fts.rowid WHERE address_fts MATCH ?",('"Абая"* AND "12"*',)).fetchall()
        self.assertEqual(found,[("12a",)])
        self.assertEqual(db.execute("SELECT count(*) FROM address_rtree WHERE max_lat>=43.23 AND min_lat<=43.245 AND max_lon>=76.90 AND min_lon<=76.915").fetchone()[0],1)
        self.assertIsNone(record({"name":"outside","place":"city"},0,0))
        db.close()
