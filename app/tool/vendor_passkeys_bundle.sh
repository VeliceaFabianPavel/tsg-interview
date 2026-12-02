#!/usr/bin/env bash
# Copies the WebAuthn bridge of the `passkeys` package into web/vendor/ and
# prints the Subresource Integrity hash to put in web/index.html.
#
# The file comes from the package version pinned in pubspec.lock, out of the
# local pub cache: nothing is downloaded from a third party at build time,
# and the web app never loads a script from another origin.
#
#   cd app && flutter pub get && tool/vendor_passkeys_bundle.sh
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(awk '/^  passkeys:$/ {found=1} found && /version:/ {gsub(/"/, "", $2); print $2; exit}' pubspec.lock)
cache="${PUB_CACHE:-$HOME/.pub-cache}/hosted/pub.dev"
source="$cache/passkeys-$version/example/web/bundle.js"
license=$(ls -d "$cache"/passkeys_web-*/ | sort -V | tail -1)LICENSE

if [[ ! -f "$source" ]]; then
  echo "Not found: $source (run 'flutter pub get' first)" >&2
  exit 1
fi

mkdir -p web/vendor/passkeys
cp "$source" web/vendor/passkeys/bundle.js
cp "$license" web/vendor/passkeys/LICENSE

sri="sha384-$(openssl dgst -sha384 -binary web/vendor/passkeys/bundle.js | openssl base64 -A)"
echo "passkeys $version -> web/vendor/passkeys/bundle.js"
echo "integrity=\"$sri\""
if ! grep -q "$sri" web/index.html; then
  echo "web/index.html has a different integrity value: update it." >&2
  exit 2
fi
