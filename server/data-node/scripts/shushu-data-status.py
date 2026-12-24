#!/usr/bin/env python3
import json, os, shutil, time
ROOT="/opt/shushu-data"
def size_dir(p, ext=None):
    n=b=0
    try:
        for dp,_,fs in os.walk(p):
            for f in fs:
                if ext and not f.endswith(ext): continue
                try:
                    n+=1; b+=os.path.getsize(os.path.join(dp,f))
                except OSError: pass
    except OSError: pass
    return n,b
def mem():
    d={}
    for line in open("/proc/meminfo"):
        k,v=line.split(":",1); d[k]=int(v.strip().split()[0])
    return d.get("MemTotal",0), d.get("MemAvailable",0)
mt,ma=mem()
du=shutil.disk_usage("/")
v4n,v4b=size_dir(ROOT+"/v4/raw",".zst")
dn,db=size_dir(ROOT+"/downloads/files")
data={
 "ts":int(time.time()*1000), "ok":True, "source":"data-node",
 "hostname":os.uname().nodename, "uptimeSec":int(float(open("/proc/uptime").read().split()[0])),
 "loadavg":[round(x,2) for x in os.getloadavg()],
 "memTotalKb":mt, "memAvailableKb":ma,
 "diskTotalGb":round(du.total/1024**3,1), "diskAvailGb":round(du.free/1024**3,1),
 "v4Years":v4n, "v4Bytes":v4b, "downloadFiles":dn, "downloadBytes":db,
 "cHttp":True, "cTunnel":True, "privateIp":"10.0.0.20"
}
tmp=ROOT+"/status.json.tmp"
open(tmp,"w").write(json.dumps(data,ensure_ascii=False))
os.replace(tmp,ROOT+"/status.json")
