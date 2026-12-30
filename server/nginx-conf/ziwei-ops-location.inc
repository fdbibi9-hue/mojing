# 公网 /ops 与 /ops/api/* 全部关闭，运维仅内网 10.0.0.10:32190 经 SSH 隧道访问
location = /ops { return 404; }
location ^~ /ops/ { return 404; }
location = /ops-version.json { return 404; }
