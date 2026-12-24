<?php
declare(strict_types=1);

namespace App\Pay\Epay\Impl;

use App\Entity\PayEntity;
use App\Pay\Base;
use App\Pay\Pay as PayInterface;
use RuntimeException;

/**
 * 易支付 V1（MPAY）下单实现。
 *
 * 只依赖 MPAY 文档公开的 /mapi.php 协议：
 * 表单提交 pid/out_trade_no/name/money/type/notify_url/return_url/clientip/device，
 * MD5 签名后返回 {code:1,payurl}，再 302 到 MPAY 收银台。
 */
final class Pay extends Base implements PayInterface
{
    public function trade(): PayEntity
    {
        $gateway = rtrim(trim((string)($this->config['gateway'] ?? '')), '/');
        $pid = trim((string)($this->config['pid'] ?? ''));
        $key = (string)($this->config['key'] ?? '');

        if ($gateway === '' || $pid === '' || $key === '') {
            throw new RuntimeException('易支付网关、PID、KEY 未配置完整');
        }
        if (!preg_match('#^https?://#i', $gateway)) {
            throw new RuntimeException('易支付网关必须是 http(s) 地址');
        }

        $parameters = [
            'pid' => $pid,
            'out_trade_no' => $this->tradeNo,
            'name' => trim((string)($this->config['product_name'] ?? '')) ?: '数术积分',
            'money' => number_format($this->amount, 2, '.', ''),
            'type' => (string)($this->code ?: 'alipay'),
            'notify_url' => $this->callbackUrl,
            'return_url' => $this->returnUrl,
            'clientip' => $this->clientIp ?: '127.0.0.1',
            'device' => 'pc',
        ];
        $parameters['sign'] = self::sign($parameters, $key);
        $parameters['sign_type'] = 'MD5';

        $response = $this->http()->post($gateway . '/mapi.php', [
            'form_params' => $parameters,
            'timeout' => 20,
            'connect_timeout' => 5,
            'http_errors' => false,
        ]);
        $body = (string)$response->getBody();
        $result = json_decode($body, true);

        if (!is_array($result) || (int)($result['code'] ?? 0) !== 1 || empty($result['payurl'])) {
            $message = is_array($result) ? (string)($result['msg'] ?? '') : '';
            throw new RuntimeException('易支付下单失败：' . ($message !== '' ? $message : mb_substr($body, 0, 160)));
        }

        $entity = new PayEntity();
        $entity->setType(PayInterface::TYPE_REDIRECT);
        $entity->setUrl((string)$result['payurl']);
        return $entity;
    }

    /**
     * 易支付 V1 签名：去掉 sign/sign_type，过滤空值，按参数名 ASCII 升序，
     * 用原始值拼 key=value，末尾追加 KEY，取小写 MD5。
     */
    public static function sign(array $parameters, string $key): string
    {
        unset($parameters['sign'], $parameters['sign_type']);
        $parameters = array_filter(
            $parameters,
            static fn($value): bool => $value !== null && $value !== ''
        );
        ksort($parameters, SORT_STRING);

        $parts = [];
        foreach ($parameters as $name => $value) {
            $parts[] = $name . '=' . $value;
        }
        return md5(implode('&', $parts) . $key);
    }
}
