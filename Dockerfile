#
# NOTE: THIS DOCKERFILE IS GENERATED VIA "apply-templates.sh"
#
# PLEASE DO NOT EDIT IT DIRECTLY.
#

# from https://www.drupal.org/docs/system-requirements/php-requirements
# PHP 8.4.29 (2026-12-17, security release). 8.4 is the newest branch Drupal 10.6 supports.
FROM php:8.4.29-apache-bookworm@sha256:72f974692444088364ed5a3e0ee089cfffa2fa710874ced3188a7719ca40c6bd

# install the PHP extensions we need
RUN set -eux; \
	\
	if command -v a2enmod; then \
# https://github.com/drupal/drupal/blob/d91d8d0a6d3ffe5f0b6dde8c2fbe81404843edc5/.htaccess (references both mod_expires and mod_rewrite explicitly)
		a2enmod expires rewrite; \
	fi; \
	\
	savedAptMark="$(apt-mark showmanual)"; \
	\
	apt-get update; \
	apt-get install -y --no-install-recommends \
		libavif-dev \
		libfreetype6-dev \
		libjpeg-dev \
		libpng-dev \
		libpq-dev \
		libwebp-dev \
		libzip-dev \
	; \
	\
	docker-php-ext-configure gd \
		--with-avif \
		--with-freetype \
		--with-jpeg=/usr \
		--with-webp \
	; \
	\
	docker-php-ext-install -j "$(nproc)" \
		gd \
		pdo_mysql \
		pdo_pgsql \
		zip \
        mysqli \
	; \
	\
# reset apt-mark's "manual" list so that "purge --auto-remove" will remove all build dependencies
	apt-mark auto '.*' > /dev/null; \
	apt-mark manual $savedAptMark; \
	ldd "$(php -r 'echo ini_get("extension_dir");')"/*.so \
		| awk '/=>/ { so = $(NF-1); if (index(so, "/usr/local/") == 1) { next }; gsub("^/(usr/)?", "", so); printf "*%s\n", so }' \
		| sort -u \
		| xargs -r dpkg-query -S \
		| cut -d: -f1 \
		| sort -u \
		| xargs -rt apt-mark manual; \
	\
	apt-get purge -y --auto-remove -o APT::AutoRemove::RecommendsImportant=false; \
	rm -rf /var/lib/apt/lists/*

# set recommended PHP.ini settings
# see https://secure.php.net/manual/en/opcache.installation.php
RUN { \
		echo 'opcache.memory_consumption=128'; \
		echo 'opcache.interned_strings_buffer=8'; \
		echo 'opcache.max_accelerated_files=4000'; \
		echo 'opcache.revalidate_freq=60'; \
	} > /usr/local/etc/php/conf.d/opcache-recommended.ini

# https://www.drupal.org/node/3298550
# Drupal now recommends sites enable PHP output buffering by default, if PHP is run as a server module
# e.g. with Apache's mod_php
RUN { \
		echo 'output_buffering=true'; \
	} > /usr/local/etc/php/conf.d/docker-php-drupal-recommended.ini

COPY --from=composer:2 /usr/bin/composer /usr/local/bin/

ENV DRUPAL_VERSION 10.6.20

# https://github.com/docker-library/drupal/pull/259
ENV COMPOSER_ALLOW_SUPERUSER 1

WORKDIR /opt/drupal
# PHP-only release: Drupal and its libraries come byte for byte from the published 10.6.20 image.
# A site that keeps its core on a volume uses /opt/drupal/vendor from here, so the two must match.
# The next Drupal update needs "composer create-project" again (see git history, commit 6f5e8bb)
# with phpmailer >= 7.4.0: Composer refuses 7.0.0 because of its security advisories.
COPY --from=smartsoft001/drupal:10.6.20@sha256:605c11e3cffc933231bc11209056d23ab98f32dcc31cfbe1fd42f3ea6867d477 /opt/drupal /opt/drupal
RUN set -eux; \
	rmdir /var/www/html; \
	ln -sf /opt/drupal/web /var/www/html; \
	composer check-platform-reqs

ENV PATH=${PATH}:/opt/drupal/vendor/bin

# Production PHP settings, hidden versions and closed paths: see README.md.
COPY conf/zz-hardening.ini /usr/local/etc/php/conf.d/zz-hardening.ini
COPY conf/zz-hardening.conf /etc/apache2/conf-available/zz-hardening.conf
RUN set -eux; a2enmod substitute; a2enconf zz-hardening; apache2ctl configtest

# vim:set ft=dockerfile:
