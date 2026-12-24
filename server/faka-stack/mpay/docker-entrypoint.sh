#!/bin/sh
set -e

mkdir -p /var/www/mpay/runtime /var/www/mpay/public/storage /var/log/nginx
chown -R www-data:www-data /var/www/mpay/runtime /var/www/mpay/public/storage /var/log/nginx

php-fpm -D
exec nginx -g 'daemon off;'
