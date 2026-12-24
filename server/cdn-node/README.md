# cdn-node — CDN 缓存节点 Nginx 配置

本目录收录墨荆自建 CDN 缓存节点（独立服务器上的只读静态边缘缓存节点）的 nginx 站点配置文件 `cdn.conf`（以及同步镜像中的同名配置）。

## 设计定位与职责

- 纯 nginx 静态缓存层，只缓存安装包与公开静态下载资源，**不存放任何业务数据库、用户隐私或账号信息**（可随时弃用重建的轻量节点）。
- 与 Cloudflare 边缘缓存配合形成双层加速：部分安装包直接命中本 CDN 节点的本地磁盘缓存（`x-cache-status: HIT`），部分命中 Cloudflare 全球边缘缓存（`cf-cache-status: HIT`）。
- 运维面板用合并口径 `effectiveCache` 评估缓存健康：4 个现役安装包中每个包只要在这两层之一命中即视为已缓存（正常状态返回 `4/4 已缓存`）。

## `cdn.conf` 关键配置点

- `proxy_cache_path` 缓存目录、容量上限、过期时间与缓存键定义；
- 对安装包 `.apk` / `.ipa` / `.zip` 的 `proxy_cache` 开启、`proxy_cache_valid` 有效期、`proxy_cache_lock` 防止缓存击穿（并发回源合并）；
- 传递真实客户端 IP 头、设置 `X-Cache-Status $upstream_cache_status` 响应头（运维面板据此判断节点缓存 HIT/MISS）；
- 源站地址（`proxy_pass`）在公开仓中已替换为文档保留 IP `203.0.113.10`。

## 部署与预热建议

1. 在你的 CDN 服务器安装 nginx，将修改后的配置放入 `/etc/nginx/conf.d/` 或 `sites-available` 并软链启用。
2. 确保证书与域名 DNS 解析指向 CDN 节点。
3. 每次发布新版安装包后，预热 4 个正式安装包 URL（并发用 `curl` 拉取一遍完整文件），使节点缓存立即建立 `HIT`。
