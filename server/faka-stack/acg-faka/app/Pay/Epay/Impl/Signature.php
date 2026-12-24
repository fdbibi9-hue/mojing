<?php
declare(strict_types=1);

namespace App\Pay\Epay\Impl;

use App\Pay\Signature as SignatureInterface;

/**
 * 易支付 V1 异步通知验签。MPAY 用 GET 参数发通知，参数值已是解码后的原文；
 * 不能再次 urldecode，也不能把金额格式化成 12.5 去验 12.50。
 */
final class Signature implements SignatureInterface
{
    public function verification(array $data, array $config): bool
    {
        $key = (string)($config['key'] ?? '');
        $sign = strtolower(trim((string)($data['sign'] ?? '')));

        if ($key === '' || !preg_match('/^[a-f0-9]{32}$/', $sign)) {
            return false;
        }

        return hash_equals(Pay::sign($data, $key), $sign);
    }
}
