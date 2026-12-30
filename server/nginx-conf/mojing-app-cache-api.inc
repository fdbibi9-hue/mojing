# Cached read-heavy App APIs — include BEFORE generic location ^~ /api/
# Only cache anonymous/shared responses. Never cache Authorization-bearing auth routes.

location = /api/app/remote-config {
    allow all;
    proxy_pass http://ziwei_next;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_set_header Connection $mojing_connection;
    proxy_set_header Upgrade $http_upgrade;
    proxy_cache app_cache;
    proxy_cache_key "$scheme$request_method$host$request_uri";
    proxy_cache_valid 200 60s;
    proxy_cache_use_stale error timeout updating http_500 http_502 http_503 http_504;
    proxy_cache_lock on;
    proxy_ignore_headers Set-Cookie;
    add_header X-Cache-Status $upstream_cache_status always;
    proxy_read_timeout 30s;
}

location = /api/app/flutter-latest {
    allow all;
    proxy_pass http://ziwei_next;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_set_header Connection $mojing_connection;
    proxy_cache app_cache;
    proxy_cache_key "$scheme$request_method$host$request_uri";
    proxy_cache_valid 200 30s;
    proxy_cache_use_stale error timeout updating http_500 http_502 http_503 http_504;
    proxy_cache_lock on;
    proxy_ignore_headers Cache-Control Set-Cookie Expires;
    add_header X-Cache-Status $upstream_cache_status always;
    proxy_read_timeout 15s;
}

location = /api/app/web-latest {
    allow all;
    proxy_pass http://ziwei_next;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_set_header Connection $mojing_connection;
    proxy_cache app_cache;
    proxy_cache_key "$scheme$request_method$host$request_uri";
    proxy_cache_valid 200 30s;
    proxy_cache_lock on;
    proxy_ignore_headers Cache-Control Set-Cookie Expires;
    add_header X-Cache-Status $upstream_cache_status always;
    proxy_read_timeout 15s;
}

location = /api/almanac/today {
    allow all;
    proxy_pass http://ziwei_next;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_set_header Connection $mojing_connection;
    proxy_cache app_cache;
    proxy_cache_key "$scheme$request_method$host$request_uri";
    proxy_cache_valid 200 300s;
    proxy_cache_lock on;
    proxy_ignore_headers Set-Cookie;
    add_header X-Cache-Status $upstream_cache_status always;
    proxy_read_timeout 30s;
}

location = /api/models {
    allow all;
    proxy_pass http://ziwei_next;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_set_header Connection $mojing_connection;
    proxy_cache app_cache;
    proxy_cache_key "$scheme$request_method$host$request_uri";
    proxy_cache_valid 200 60s;
    proxy_cache_use_stale error timeout updating http_500 http_502 http_503 http_504;
    proxy_cache_lock on;
    proxy_ignore_headers Cache-Control Set-Cookie Expires;
    add_header X-Cache-Status $upstream_cache_status always;
    proxy_read_timeout 30s;
}
