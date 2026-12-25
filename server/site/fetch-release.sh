#!/bin/bash
# Runs on the site's server: puts a copy of a GitHub release into /var/www/exokey-download (https://exokey.top/download/).
# Usage from the Mac: ssh root@<server> 'bash -s' -- <version> <sha256> < server/site/fetch-release.sh
set -euo pipefail
VER="${1:?version}"; SHA="${2:?sha256}"
[[ "$VER" =~ ^[0-9]+(\.[0-9]+)+$ && "$SHA" =~ ^[0-9a-f]{64}$ ]] || { echo "bad version or sha256" >&2; exit 1; }
DIR="${DIR:-/var/www/exokey-download}"; NAME="ExoKey-$VER.zip"
mkdir -p "$DIR"
TMP="$(mktemp "$DIR/.new.XXXXXX")"; trap 'rm -f "$TMP"' EXIT
curl -fsSL --retry 3 -o "$TMP" "https://github.com/jandiradmin/ExoKey/releases/download/v$VER/$NAME"
# the page shows this sum: a file that differs never gets published
echo "$SHA  $TMP" | sha256sum -c --quiet -
chmod 644 "$TMP"; mv "$TMP" "$DIR/$NAME"
echo "$SHA  $NAME" > "$DIR/$NAME.sha256"
echo "https://exokey.top/download/$NAME"
