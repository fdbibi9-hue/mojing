/** @type {import('next').NextConfig} */

// 手机等设备通过局域网 IP 访问 dev 服务时，Next 15+ 会做跨源校验，
// 未登记的 Origin 会拦掉 HMR websocket 与 dev 资源。这里从环境变量读取，
// 逗号分隔，例如：NEXT_DEV_ALLOWED_ORIGINS=192.168.1.8,192.168.137.1
const allowedDevOrigins = (process.env.NEXT_DEV_ALLOWED_ORIGINS || '127.0.0.1,localhost')
  .split(',')
  .map((s) => s.trim())
  .filter(Boolean);

const nextConfig = {
  transpilePackages: ['lunar-javascript'],
  // 开发环境的悬浮指示器固定在左下角，手机上正好压住 AI 面板的输入框，直接关掉
  devIndicators: false,
  // 不对外暴露框架版本指纹
  poweredByHeader: false,
  ...(allowedDevOrigins.length > 0 ? { allowedDevOrigins } : {}),
};

module.exports = nextConfig;
