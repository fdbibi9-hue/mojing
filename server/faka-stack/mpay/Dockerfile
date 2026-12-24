# 复用已拉取的 acg-faka 运行时（PHP 8.2 + nginx + php-fpm + 所需扩展），
# 避免在 1.7G 内存的小机上重新拉取/编译一套 PHP 镜像。
FROM ghcr.io/lizhipay/acg-faka:latest

ENV TZ=Asia/Shanghai
WORKDIR /var/www/mpay

COPY . /var/www/mpay

RUN set -eux; \
    composer config -g repos.packagist composer https://mirrors.aliyun.com/composer/; \
    composer install --no-dev --prefer-dist --no-interaction --optimize-autoloader; \
    mkdir -p runtime public/storage; \
    chown -R www-data:www-data runtime public/storage

RUN rm -f /usr/local/etc/php-fpm.d/*.conf

COPY docker-nginx.conf /etc/nginx/nginx.conf
COPY docker-fpm.conf /usr/local/etc/php-fpm.d/zz-mpay.conf
COPY docker-entrypoint.sh /usr/local/bin/mpay-entrypoint
RUN chmod +x /usr/local/bin/mpay-entrypoint \
    && nginx -t -c /etc/nginx/nginx.conf \
    && php-fpm -t

EXPOSE 80
ENTRYPOINT ["/usr/local/bin/mpay-entrypoint"]
