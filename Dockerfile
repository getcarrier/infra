# One image for carrierbbs.com: the static website, the art editor, and the demo board behind them.
# nginx serves the site and proxies /ws to the board; telnet and SSH reach the board through
# Fly's TCP proxy with the PROXY protocol header.

FROM php:8.5-cli AS php
RUN apt-get update \
    && apt-get install -y --no-install-recommends git unzip libgmp-dev libicu-dev \
    && docker-php-ext-install -j"$(nproc)" gmp intl pcntl \
    && rm -rf /var/lib/apt/lists/*
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
ENV COMPOSER_ALLOW_SUPERUSER=1

# The website: built from getcarrier/website, with the docs pulled from getcarrier/docs.
FROM php AS website
ARG WEBSITE_REF=main
# The commits being built (set by bin/deploy). A new commit changes the argument, which rebuilds
# this stage instead of reusing a cached clone.
ARG WEBSITE_SHA=unknown
ARG DOCS_SHA=unknown
RUN echo "website ${WEBSITE_SHA}, docs ${DOCS_SHA}" \
    && git clone --depth 1 --branch "${WEBSITE_REF}" https://github.com/getcarrier/website /site
WORKDIR /site
COPY docker/website.env /site/.env
RUN composer install --no-dev --no-interaction --prefer-dist --optimize-autoloader \
    && php tempest discovery:generate \
    && php tempest docs:pull \
    && composer build \
    && php tempest site:check

# The art editor: a static app from getcarrier/editor, served at editor.carrierbbs.com.
FROM node:22-bookworm-slim AS editor
ARG EDITOR_REF=main
RUN apt-get update && apt-get install -y --no-install-recommends git ca-certificates && rm -rf /var/lib/apt/lists/*
ARG EDITOR_SHA=unknown
RUN echo "editor ${EDITOR_SHA}" \
    && git clone --depth 1 --branch "${EDITOR_REF}" https://github.com/getcarrier/editor /editor
WORKDIR /editor
RUN npm ci --no-audit --no-fund && npm run build

# The demo board: a board made from the starter project, the way anyone would make one.
FROM php AS board
ARG CARRIER_VERSION=^0.2.1
# The newest framework and starter project tags (set by bin/deploy), so a release rebuilds the board.
ARG CARRIER_TAGS=unknown
RUN echo "carrier ${CARRIER_TAGS}" \
    && composer create-project carrier/app /board "${CARRIER_VERSION}" --no-interaction --prefer-dist --no-scripts
WORKDIR /board
COPY docker/board.env /board/.env
RUN php carrier install board \
    && php carrier install web \
    && php carrier install games \
    && rm -rf storage .carrier \
    && ln -s /data/storage storage

FROM php
RUN apt-get update \
    && apt-get install -y --no-install-recommends nginx tini \
    && rm -rf /var/lib/apt/lists/* \
    && rm -f /etc/nginx/sites-enabled/default
COPY --from=website /site/public /srv/website
COPY --from=editor /editor/dist /srv/editor
COPY --from=board /board /board
COPY docker/nginx.conf /etc/nginx/nginx.conf
COPY docker/entrypoint.sh /usr/local/bin/entrypoint
RUN chmod +x /usr/local/bin/entrypoint
EXPOSE 8080 2323 2222
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint"]
