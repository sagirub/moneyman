FROM node:25 AS builder

ENV PUPPETEER_SKIP_CHROMIUM_DOWNLOAD=true

WORKDIR /app

COPY package.json package-lock.json tsconfig.json ./
COPY patches ./patches

RUN npm ci

# EXPERIMENT: build israeli-bank-scrapers from eshaham/israeli-bank-scrapers PR #1209
# (OneZero Cloudflare mTLS + TLS fingerprint fix), pinned to an exact commit.
# To revert to the npm release, delete this block.
ARG IBS_REPO=https://github.com/RebliNk17/israeli-bank-scrapers.git
ARG IBS_SHA=8ca4474ddd236fe07be7df4834dafd5e063c766e
RUN git init -q /tmp/ibs && cd /tmp/ibs \
    && git fetch -q --depth=1 "$IBS_REPO" "$IBS_SHA" \
    && git checkout -q FETCH_HEAD \
    && test "$(git rev-parse HEAD)" = "$IBS_SHA" \
    && npm ci --ignore-scripts \
    && npm run build \
    && rm -rf /app/node_modules/israeli-bank-scrapers/lib \
    && cp -R lib /app/node_modules/israeli-bank-scrapers/lib \
    && cd /app && npx patch-package \
    && rm -rf /tmp/ibs

COPY src ./src
COPY report ./report

RUN npm run build && \
    npm prune --omit=dev && \
    npm cache clean --force && \
    rm -rf src report

FROM node:25-slim AS runner

ARG MONEYMAN_BUILD_SHA=unknown

ENV NODE_ENV=production
ENV PUPPETEER_SKIP_CHROMIUM_DOWNLOAD=true
ENV PUPPETEER_EXECUTABLE_PATH=/usr/bin/chromium
ENV MONEYMAN_BUILD_SHA=$MONEYMAN_BUILD_SHA

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        chromium libnss3 \
        fonts-noto-core fonts-noto-unhinted \
        libatk-bridge2.0-0 libgtk-3-0 libdrm2 libgbm1 \
        libx11-xcb1 libxcomposite1 libxdamage1 libxfixes3 libxkbcommon0 libxrandr2 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY --from=builder /app/package.json ./
COPY --from=builder /app/package-lock.json ./
COPY --from=builder /app/node_modules ./node_modules
COPY --from=builder /app/dst ./dst
COPY .env.schema ./
COPY --chmod=755 docker-entrypoint.sh /usr/local/bin/

ENV MONEYMAN_UNSAFE_STDOUT=false
ENV MONEYMAN_LOG_FILE_PATH=/tmp/moneyman.log
ENV MONEYMAN_PUBLIC_LOG_FD=3

ENTRYPOINT ["docker-entrypoint.sh"]
