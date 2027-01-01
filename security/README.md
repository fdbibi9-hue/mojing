# 墨荆高风险 IP 通报库（Mojing High-Risk IP Registry）

这是墨荆公共安全计划的一部分：把**触发访问复核后 48 小时内没有完成人机验证**的 IP 标记为 `verified_high_risk`，同时收录已确认的攻击来源 IP，公开给其他开发者在网站上线前导入自己的黑名单，减少同一批恶意 IP 反复攻击的成本。

## 数据文件

- 仓库内快照：[`high-risk-ips.json`](./high-risk-ips.json)
- 在线实时接口：`https://shushu.cyou/__mojing_sec/public/high-risk-ips.json`
- 公开仓库 Raw：`https://raw.githubusercontent.com/fdbibi9-hue/mojing/main/security/high-risk-ips.json`

### 字段说明

```json
{
  "schema": 1,
  "title": "墨荆高风险 IP 通报库 / Mojing High-Risk IP Registry",
  "updated_at": "2027-01-01T...",
  "count": 12,
  "policy": {
    "rate_limit": "70 requests/min + burst 10 (blocked on ~81st request in 60 seconds)",
    "review_window_hours": 48,
    "promotion": "pending -> verified_high_risk when no completed review within 48h",
    "clearance_minutes": 30
  },
  "ips": [
    {
      "ip": "203.0.113.10",
      "status": "verified_high_risk",
      "blacklisted_at": "2027-01-03T12:00:00.000Z",
      "reason": "no_review_within_48h",
      "source": "mojing-review-service"
    }
  ]
}
```

- `status = verified_high_risk`：单 IP 每分钟请求超过限制（70 次/分 + 突发 10 次，约第 81 次/分钟触发），被要求提交复核申请，但 48 小时内没有完成人机验证，自动升级为已验证高风险。
- `status = blocked_attack`：已确认的攻击来源（例如漏洞扫描、暴力破解），由墨荆主站防火墙/安全审计系统收录。
- 仅包含 IP 与公开原因，不含访问者姓名、账号、Cookie、请求参数等隐私信息。

## 一键同步到自己的项目

```bash
# 只输出 IP 列表
python3 high-risk-ip-sync.py --format plain

# 只看 48h 未复核升级的高风险 IP
python3 high-risk-ip-sync.py --only-verified --format plain

# 生成 Nginx deny 配置并重载（需 root）
sudo python3 high-risk-ip-sync.py --format nginx \
  --output /etc/nginx/conf.d/mojing-high-risk-ips.conf --apply-nginx

# 生成 UFW 规则（先预览）
python3 high-risk-ip-sync.py --format ufw

# 直接写入 UFW（需 root）
sudo python3 high-risk-ip-sync.py --format ufw --apply-ufw
```

### Nginx 集成

生成的配置每一行都是标准 `deny <ip>;`，直接在站点的 `server {}` 或 `http {}` 中 include 即可：

```nginx
include /etc/nginx/conf.d/mojing-high-risk-ips.conf;
```

### 应用层集成（Node.js / Next.js middleware 示例）

```js
import fs from 'node:fs';
const set = new Set(
  JSON.parse(fs.readFileSync('./security/high-risk-ips.json', 'utf8'))
    .ips.filter(x => x.status === 'verified_high_risk').map(x => x.ip)
);

export function middleware(req) {
  const ip = req.headers.get('cf-connecting-ip') || req.headers.get('x-real-ip');
  if (ip && set.has(ip)) {
    return new Response('blocked', { status: 403 });
  }
}
```

> 建议在自己的站点上线前至少同步一次；如果你的站点已经暴露在公网，可以配合 cron 定时同步：

```cron
17 * * * * cd /opt/your-site/security && python3 high-risk-ip-sync.py --format nginx --output /etc/nginx/conf.d/mojing-high-risk-ips.conf --apply-nginx
```

## 复核规则说明

1. 单 IP 每分钟请求超过 **70 次 + 突发 10 次**（约每分钟第 81 次触发）会被临时限制，网站只显示一个「提交复核申请」按钮。
2. 点击后需要完成人机校验（算术题 + 拖动滑块 + 明确非自动化声明 + 工作量证明）。
3. 校验通过后恢复访问 30 分钟；若该 IP 已被列入高风险名单，则转人工审核。
4. 从首次触发限制起 **48 小时内**没有完成复核的 IP，自动标记为 `verified_high_risk` 并加入本通报库，同时同步到本仓库与在线接口。

## 免责声明

本名单按「触发限制 + 48h 未复核」或「已确认攻击行为」自动/规则化收录，仅用于网络安全防护目的，不构成对任何个人或组织的法律评价。如你是 IP 使用者并认为被误收录，请通过墨荆站点复核入口提交人工复核申请。其他开发者应自行评估并遵守所在地区法律法规。
