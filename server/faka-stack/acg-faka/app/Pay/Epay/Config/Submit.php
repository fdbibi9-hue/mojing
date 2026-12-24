<?php
declare(strict_types=1);

return [
    [
        'name' => 'gateway',
        'title' => '易支付网关根地址',
        'type' => 'input',
        'placeholder' => 'https://pay.shushu.cyou',
        'required' => true,
        'help' => '只填根地址，不要带 /mapi.php 或 /submit.php',
    ],
    [
        'name' => 'pid',
        'title' => '商户 PID',
        'type' => 'input',
        'required' => true,
    ],
    [
        'name' => 'key',
        'title' => '商户 KEY',
        'type' => 'password',
        'required' => true,
        'help' => '只保存在服务器，不会输出到前端',
    ],
    [
        'name' => 'product_name',
        'title' => '默认商品名',
        'type' => 'input',
        'required' => false,
        'default' => '数术积分',
    ],
];
