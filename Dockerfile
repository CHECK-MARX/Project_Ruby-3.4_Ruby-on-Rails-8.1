FROM node:22-bookworm-slim AS assets
WORKDIR /build
COPY package.json yarn.lock ./
RUN corepack yarn install --frozen-lockfile --non-interactive
COPY app/javascript app/javascript
RUN corepack yarn build

FROM python:3.12-slim-bookworm AS python
FROM ghcr.io/astral-sh/uv:0.13.12 AS uv

FROM ruby:3.4.13-slim-bookworm AS base
WORKDIR /app
ENV RAILS_ENV=production \
    BUNDLE_DEPLOYMENT=1 \
    BUNDLE_PATH=/usr/local/bundle \
    BUNDLE_WITHOUT=development:test \
    CODE_UNIVERSE_STORAGE_ROOT=/var/lib/code-universe \
    CODE_UNIVERSE_REPO_ROOT=/repos \
    CODE_UNIVERSE_PYTHON=/opt/analyzer/bin/python \
    PYTHONDONTWRITEBYTECODE=1
RUN apt-get update -qq && apt-get install --no-install-recommends -y \
    ca-certificates git libpq5 libbz2-1.0 libffi8 libgdbm6 libgdbm-compat4 \
    liblzma5 libncursesw6 libreadline8 libsqlite3-0 libuuid1 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=python /usr/local/ /usr/local/

FROM base AS build
RUN apt-get update -qq && apt-get install --no-install-recommends -y \
    build-essential libpq-dev libyaml-dev pkg-config && rm -rf /var/lib/apt/lists/*
COPY Gemfile Gemfile.lock ./
RUN bundle install --jobs 4
COPY --from=uv /uv /usr/local/bin/uv
COPY analyzer/pyproject.toml analyzer/uv.lock analyzer/
RUN UV_PROJECT_ENVIRONMENT=/opt/analyzer UV_NO_PYTHON_DOWNLOADS=1 \
    uv sync --project analyzer --locked --no-dev --no-install-project --python /usr/local/bin/python3.12
COPY . .
COPY --from=assets /build/app/assets/builds/ app/assets/builds/
RUN SECRET_KEY_BASE_DUMMY=1 bundle exec rails assets:precompile

FROM base AS production
RUN groupadd --gid 10001 codeuniverse && useradd --uid 10001 --gid 10001 --create-home codeuniverse \
    && install -d -o codeuniverse -g codeuniverse -m 0700 /var/lib/code-universe /app/tmp \
    && install -d -m 0755 /repos
COPY --from=build /usr/local/bundle /usr/local/bundle
COPY --from=build /opt/analyzer /opt/analyzer
COPY --from=build /app /app
USER 10001:10001
EXPOSE 3000
CMD ["bundle", "exec", "rails", "server", "-b", "0.0.0.0"]
