# 墨荆 QQ 机器人内网接口（仅主服 127.0.0.1:32191，Bearer 令牌鉴权）
location ^~ /api/bot/ {
    allow all;
    proxy_pass http://127.0.0.1:32191/;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_read_timeout 30s;
    proxy_send_timeout 30s;
    client_max_body_size 16k;
}
