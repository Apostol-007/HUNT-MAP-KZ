"""Root-owned local broker; only qaztrail UID and exact actions accepted."""
import json
import os
import pwd
import socket
import struct
import subprocess
import sys

allowed=pwd.getpwnam("qaztrail").pw_uid
# systemd socket activation passes a listening socket on fd 3.
listener=socket.socket(fileno=3)
while True:
    client,_=listener.accept()
    with client:
        client.settimeout(2)
        try:
            pid,uid,gid=struct.unpack("3i",client.getsockopt(socket.SOL_SOCKET,socket.SO_PEERCRED,12))
            action=client.recv(64).decode("ascii").strip()
            if uid!=allowed or action not in ("start","stop","journal"):
                result={"code":1,"output":""}
            else:
                p=subprocess.run(["/usr/local/sbin/qaz-satellite-control",action],capture_output=True,text=True,timeout=5)
                print("action",action,"uid",uid,"code",p.returncode,flush=True)
                result={"code":p.returncode,"output":p.stdout[-24000:]}
            client.sendall(json.dumps(result,ensure_ascii=False).encode())
        except (OSError,ValueError,subprocess.TimeoutExpired):
            pass
