# nginx-conf — 主站与支付相关 Nginx 配置

本目录收录生产主站 Nginx 配置文件快照，用于参考反向代理分流、TLS、安全响应头、安装包发布/退役策略与运维面板入口保护。

## 文件一览

- `shushu.cyou.conf`：**主站核心站点配置**。包含：
  - SSL 证书路径（Let's Encrypt）与 HTTPS 跳转、HTTP/2；
  - `location /api/auth/`：反代 Next `:3000`（并正确转发 `Host`、`X-Real-IP`、`X-Forwarded-For`、`X-Forwarded-Proto`、`CF-Connecting-IP`）；
  - `location /api/` 业务 API 分流（避免与认证/发卡路径冲突，SSE 解读需关闭代理缓冲 `proxy_buffering off` 或按路由配置长超时）；
  - 当前 4 个正式安装包的静态白名单放行，以及**退役/旧安装包 `return 410` 规则**；
  - `/cashier/`、`/mapi.php`、`/api/cashier/`、`/mpay-assets/`、`/storage/` 反代至 MPAY `127.0.0.1:18082`；
  - `/ops/` 运维面板入口（未登录访问 API 由后端返回 401）；
  - 静态页面与客户端下载页缓存控制（HTML 与 `app-version.json` 设置短缓存或不缓存，大安装包长缓存供 CDN 加速）。
- `00-nginx-main.conf`：Nginx 全局主配置参考。
- `ip-direct.conf`：IP 直连访问配置（仅内部/回源使用，注意源站 IP 已脱敏为 `203.0.113.10` 等保留示例地址）。
- `mpay-8088.conf`：MPAY 相关辅助站点配置。

## 使用注意

1. 本目录中的公网 IP 均已替换为 RFC 5737 文档保留 IP（`203.0.113.10` 主站、`198.51.100.20` CDN），内网 IP 替换为 `10.0.0.x`。部署到你自己的服务器时，按自己的实际域名、证书路径、内网网卡 IP 和目录路径修改。
2. 修改后务必先测试配置再热加载，切勿直接 `restart` 导致语法错误时全站中断：
   ```bash
   nginx -t && systemctl reload nginx
   ```
3. 站点 TLS 私钥文件仅存于服务器 `/etc/letsencrypt/` 等系统目录，**绝不要放进仓库**。
