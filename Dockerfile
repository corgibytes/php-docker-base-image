# Pin the exact PHP patch release and Debian release. Bump PHP_VERSION for each
# PHP security release (https://www.php.net/supported-versions.php).
ARG PHP_VERSION=8.5.13
FROM php:${PHP_VERSION}-apache-trixie

ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update && \
    apt-get install -y \
        apt-transport-https \
        apt-utils \
        curl \
        gnupg \
        inetutils-ping \
        less \
        libpng-dev \
        libzip-dev \
        locales \
        mariadb-client \
        nano \
        postfix \
        unixodbc \
        unixodbc-dev \
        unzip \
        wget \
        zlib1g-dev

ADD https://curl.se/ca/cacert.pem /etc/ssl/certs/mozilla.pem

RUN cp /etc/apache2/mods-available/rewrite.load /etc/apache2/mods-enabled
RUN service postfix start
RUN echo "en_US.UTF-8 UTF-8" > /etc/locale.gen
RUN locale-gen

# Microsoft signs repos created after April 2025 (incl. Debian 13) with microsoft-2025.asc.
# Pin its fingerprint, as published at https://learn.microsoft.com/en-us/linux/packages,
# so the build fails if the key we download is ever not the one we expect.
# (A plain shell variable, not an ARG, so it can't be overridden with --build-arg.)
RUN expected_fpr=AA86F75E427A19DD33346403EE4D7792F748182B && \
    curl -fsSL -o /tmp/microsoft.asc https://packages.microsoft.com/keys/microsoft-2025.asc && \
    fpr="$(gpg --show-keys --with-colons /tmp/microsoft.asc | awk -F: '$1 == "fpr" { print $10 }')" && \
    if [ "$fpr" != "$expected_fpr" ]; then echo "Microsoft signing key fingerprint mismatch: got '$fpr'" >&2; exit 1; fi && \
    gpg --dearmor -o /usr/share/keyrings/microsoft-prod.gpg /tmp/microsoft.asc && \
    rm /tmp/microsoft.asc
# Use the Microsoft repo that matches the image's Debian release (13/trixie), not a hard-coded 12.
RUN . /etc/os-release && \
    curl -fsSL "https://packages.microsoft.com/config/debian/${VERSION_ID}/prod.list" > /etc/apt/sources.list.d/mssql-release.list
RUN apt-get update

ENV ACCEPT_EULA=Y
RUN apt-get install -y msodbcsql18 mssql-tools18
RUN apt-get install -y libgssapi-krb5-2

RUN echo 'export PATH="$PATH:/opt/mssql-tools18/bin"' >> ~/.bash_profile
RUN echo 'export PATH="$PATH:/opt/mssql-tools18/bin"' >> ~/.bashrc
RUN . ~/.bashrc

RUN docker-php-ext-install \
    gd \
    mysqli \
    pdo_mysql \
    zip
RUN pear config-set php_ini `php --ini | grep "Loaded Configuration" | sed -e "s|.*:\s*||"` system

RUN pecl install \
    sqlsrv \
    pdo_sqlsrv \
    xdebug

COPY php.ini /usr/local/etc/php/

# Copy Composer from the official image rather than running an unverified installer script.
COPY --from=composer:2.11 /usr/bin/composer /usr/local/bin/composer
