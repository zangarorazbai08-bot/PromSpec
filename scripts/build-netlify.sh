#!/usr/bin/env bash
set -euo pipefail

: "${FLUTTER_VERSION:?Configure the Flutter SDK version}"
: "${STROY_API_ORIGIN:?Configure the HTTPS origin of the Stroy APP API}"

api_origin="${STROY_API_ORIGIN%/}"
if [[ ! "$api_origin" =~ ^https://[a-zA-Z0-9.-]+(:[0-9]+)?$ ]]; then
  printf '%s\n' 'STROY_API_ORIGIN must be an HTTPS origin without a path.' >&2
  exit 1
fi

sdk="${NETLIFY_CACHE_DIR:-$PWD/.netlify/cache}/flutter-$FLUTTER_VERSION"
if [[ ! -x "$sdk/bin/flutter" ]]; then
  mkdir -p "$(dirname "$sdk")"
  git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$sdk"
fi

cd frontend/stroy_app
"$sdk/bin/flutter" --disable-analytics
"$sdk/bin/flutter" build web --no-wasm-dry-run --dart-define=API_BASE_URL=/api
cp web/_headers build/web/_headers
printf '/api/* %s/api/:splat 200!\n/* /index.html 200\n' "$api_origin" > build/web/_redirects
