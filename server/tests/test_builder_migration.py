from server import admin_ops as a

def test_missing_transient_never_queried(monkeypatch):
    calls=[]
    monkeypatch.setattr(a.Path,"exists",lambda self:False)
    monkeypatch.setattr(a,"unit_state",lambda unit:(calls.append(unit) or {"name":unit,"state":"inactive"}))
    assert a.builder_state()["name"]=="qaz-satellite-worker.service"
    assert calls==["qaz-satellite-worker.service"]
