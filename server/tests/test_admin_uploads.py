import hashlib
import io
import plistlib
import zipfile
from fastapi.testclient import TestClient
from server.app import app
from server import admin_uploads as u

H={"X-Qaz-Admin":"1","X-Qaz-User":"admin","Origin":"https://admin.qaztrail.kz","X-Qaz-Action":"upload"}

def test_resume_publish_no_overwrite(tmp_path,monkeypatch):
    stage=tmp_path/"stage"; dest=tmp_path/"release"
    stage.mkdir();dest.mkdir()
    monkeypatch.setattr(u,"STAGE",stage);monkeypatch.setattr(u,"DEST",dest);monkeypatch.setattr(u,"RESERVE",0)
    buf=io.BytesIO()
    with zipfile.ZipFile(buf,"w") as z:
        z.writestr("Payload/Test.app/Info.plist",plistlib.dumps({"CFBundleIdentifier":"test.app","CFBundleVersion":"1"}))
    content=buf.getvalue()
    c=TestClient(app);url="/ops/v2/uploads"
    spec={"name":"test.ipa","size":len(content),"sha256":hashlib.sha256(content).hexdigest()}
    assert c.post(url,json=spec).status_code==403
    d=c.post(url,json=spec,headers=H).json()
    target=url+"/"+d["id"]
    mid=len(content)//2
    headers=H|{"Content-Type":"application/octet-stream"}
    assert c.put(target+"?offset=0",content=content[:mid],headers=headers).json()["offset"]==mid
    assert c.post(url,json=spec,headers=H).json()["offset"]==mid
    assert c.put(target+"?offset=0",content=content[:mid],headers=headers).status_code==409
    assert c.put(target+"?offset="+str(mid),content=content[mid:],headers=headers).status_code==200
    assert c.post(target+"/publish",headers=H).status_code==200
    assert (dest/"test.ipa").read_bytes()==content
    assert c.delete(target,headers=H).status_code==409
    assert c.post(url,json=spec|{"sha256":"0"*64},headers=H).status_code==409
