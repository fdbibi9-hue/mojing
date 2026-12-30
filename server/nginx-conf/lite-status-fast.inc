location = /api/lite/status {
    limit_req zone=t54_api_rl burst=40 nodelay;
    limit_conn t54_conn_perip 20;
    allow all;
    proxy_pass http://mojing_lite_fast;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection $mojing_connection;
    proxy_connect_timeout 3s;
    proxy_next_upstream error timeout http_502 http_503 http_504;
    proxy_read_timeout 30s;
    proxy_send_timeout 30s;
    proxy_cache off;
}
