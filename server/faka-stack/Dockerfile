FROM php:8.2-apache

ENV TZ=Asia/Shanghai
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        libfreetype6-dev libjpeg62-turbo-dev libpng-dev \
        libzip-dev libonig-dev libxml2-dev unzip \
    && docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j2 pdo_mysql mbstring gd bcmath zip dom \
    && a2enmod rewrite headers expires \
    && rm -rf /var/lib/apt/lists/*

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
WORKDIR /var/www/html
COPY . .

RUN composer install --no-dev --prefer-dist --no-interaction --optimize-autoloader \
    && mkdir -p runtime public/storage \
    && chown -R www-data:www-data runtime public/storage

COPY docker-apache.conf /etc/apache2/sites-available/000-default.conf
COPY docker-php.ini /usr/local/etc/php/conf.d/zz-mpay.ini
COPY docker-mpm.conf /etc/apache2/mods-available/mpm_prefork.conf
RUN a2dismod mpm_event || true; a2enmod mpm_prefork \
    && apache2ctl -t

EXPOSE 80
