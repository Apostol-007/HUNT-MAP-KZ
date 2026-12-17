"""Exercise seasonal failover without network, GDAL or production files."""
import sys
from pathlib import Path
import pytest

sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"tools"))
import migrate_satellite_v2 as migration

@pytest.mark.parametrize("failure",[migration.CoverageGap,migration.SourceUnavailable])
def test_fallback_uses_real_spring_package(tmp_path,monkeypatch,failure):
    attempts=[]
    def discover(bounds,quarter):
        attempts.append(quarter)
        if quarter=="Q3": raise failure("unavailable")
        return ["test"]
    def build(root,bounds,tiles,quarter):
        root.mkdir()
        return {"period":"2025-"+quarter}
    monkeypatch.setattr(migration,"discover",discover)
    monkeypatch.setattr(migration,"build",build)
    monkeypatch.setattr(migration,"verify",lambda p,r:[(z,1) for z in range(8,14)])
    monkeypatch.setattr(migration,"verify_coverage",lambda *args:None)
    path,record,levels=migration.build_replacement(tmp_path,tmp_path/"old.mbtiles",[76,43,77,44])
    assert attempts==["Q3","Q2"]
    assert record["period"]=="2025-Q2"
    assert path==tmp_path/"Q2/maps/satellite-v2/pilot.mbtiles"
    assert len(levels)==6

def test_both_quarters_fail_preserves_old(tmp_path,monkeypatch):
    old=tmp_path/"old.mbtiles"
    old.write_bytes(b"original")
    def fail(*args): raise migration.SourceUnavailable("no data")
    monkeypatch.setattr(migration,"discover",fail)
    with pytest.raises(migration.CoverageGap,match="Q3:.*Q2:"):
        migration.build_replacement(tmp_path,old,[76,43,77,44])
    assert old.read_bytes()==b"original"
