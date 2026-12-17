"""Stop only the background builder under sustained host memory pressure."""
import subprocess
import time
from pathlib import Path

def available_kib():
    for line in Path("/proc/meminfo").read_text().splitlines():
        if line.startswith("MemAvailable:"):
            return int(line.split()[1])
    raise RuntimeError("MemAvailable missing")

def main():
    unit="qaz-satellite-worker.service"
    if subprocess.run(["/usr/bin/systemctl","is-active","--quiet",unit]).returncode:
        return
    for _ in range(3):
        if available_kib() >= 250*1024:
            return
        time.sleep(2)
    print("Sustained low memory: stopping satellite builder; published packages preserved",flush=True)
    subprocess.run(["/usr/bin/systemctl","stop","--no-block",unit],check=True)

if __name__=="__main__":
    main()
