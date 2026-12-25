#!/bin/bash
# Usage: scripts/release.sh 0.1.0
# Builds the app, packs build/ExoKey-<ver>.zip, tags v<ver>, publishes the GitHub release (main, needs `gh auth login` once)
# and a backup release on git.exokey.top (needs a Gitea token, see below). Keeps only the latest release in both.
# Then copies the archive to exokey.top/download/ and updates the version on the site.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/bin:$PATH"
VER="${1:?version, e.g. 0.1.0}"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VER" Resources/Info.plist
SIGN_IDENTITY="Developer ID Application" scripts/build_app.sh
ZIP="build/ExoKey-$VER.zip"
rm -f "$ZIP"
ditto -c -k --keepParent build/ExoKey.app "$ZIP"
# Apple's notary (login saved once: xcrun notarytool store-credentials exokey --team-id RU5B5M38AJ). Nothing is published if it refuses:
# the ticket can be stapled only to an accepted app. Then the archive is made again, with the ticket inside.
xcrun notarytool submit "$ZIP" --keychain-profile exokey --wait
xcrun stapler staple build/ExoKey.app
spctl --assess --type execute -v build/ExoKey.app
rm -f "$ZIP"
ditto -c -k --keepParent build/ExoKey.app "$ZIP"
shasum -a 256 "$ZIP" | tee "$ZIP.sha256"
git add Resources/Info.plist
git commit -m "Release $VER" || true
git tag -f "v$VER"
git push origin HEAD
git push -f origin "v$VER"
NOTES="docs/release-notes/$VER.md"

# GitHub — the main place: code and tag first (gh would otherwise tag GitHub's old main), then the release.
# Only the latest release is kept (the updater and Homebrew need just it); old tags stay as code history.
git push github HEAD
git push github "v$VER"
if gh auth status >/dev/null 2>&1; then
  gh release delete "v$VER" -y --repo jandiradmin/ExoKey 2>/dev/null || true
  gh release create "v$VER" "$ZIP" "$ZIP.sha256" --repo jandiradmin/ExoKey --title "ExoKey $VER" --verify-tag --latest \
     $( [ -f "$NOTES" ] && echo --notes-file "$NOTES" || echo --generate-notes )
  for old in $(gh release list --repo jandiradmin/ExoKey --limit 50 --json tagName -q '.[].tagName'); do
    [ "$old" != "v$VER" ] && gh release delete "$old" -y --repo jandiradmin/ExoKey
  done
  echo "Published: https://github.com/jandiradmin/ExoKey/releases/tag/v$VER"
else
  echo "gh is not logged in. Run: gh auth login   — or upload $ZIP manually at https://github.com/jandiradmin/ExoKey/releases/new?tag=v$VER"
fi

# git.exokey.top (Gitea) — the backup copy. Needs a token with "write:repository" in ~/.config/exokey-gitea-token.
GT="$HOME/.config/exokey-gitea-token"
if [ -f "$GT" ]; then
  API=https://git.exokey.top/api/v1/repos/yan/ExoKey
  AUTH="Authorization: token $(tr -d '[:space:]' < "$GT")"
  BODY=$(python3 -c 'import json,sys,os; n=sys.argv[3]; print(json.dumps({"tag_name":sys.argv[1],"name":"ExoKey "+sys.argv[2],"body":open(n).read() if os.path.exists(n) else ""}))' "v$VER" "$VER" "$NOTES")
  # everything there now is replaced by this one release
  for r in $(curl -fsS -H "$AUTH" "$API/releases?limit=50" | python3 -c 'import json,sys; [print(r["id"]) for r in json.load(sys.stdin)]'); do
    curl -fsS -X DELETE -H "$AUTH" "$API/releases/$r" >/dev/null
  done
  id=$(curl -fsS -X POST -H "$AUTH" -H "Content-Type: application/json" -d "$BODY" "$API/releases" | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')
  for f in "$ZIP" "$ZIP.sha256"; do
    curl -fsS -X POST -H "$AUTH" -F "attachment=@$f" "$API/releases/$id/assets?name=$(basename "$f")" >/dev/null
  done
  echo "Backup: https://git.exokey.top/yan/ExoKey/releases/tag/v$VER"
else
  echo "No $GT: the backup release on git.exokey.top was skipped (code and tag are there)."
fi

# exokey.top: the copy of the archive on our server, then the version and the SHA-256 on the pages
SHA="$(cut -d' ' -f1 "$ZIP.sha256")"
SITE_HOST="${EXOKEY_SITE_HOST:-root@2.31.6.223}"
if ssh -o ConnectTimeout=10 "$SITE_HOST" 'bash -s' -- "$VER" "$SHA" < server/site/fetch-release.sh; then
  printf '{\n  "version": "%s",\n  "sha256": "%s",\n  "mb": %s\n}\n' "$VER" "$SHA" "$(( $(stat -f %z "$ZIP") / 1000000 ))" > tools/site/release.json
  node tools/site/build.mjs
  git add tools/site/release.json docs
  git commit -m "Site: version $VER" || true
  git push origin HEAD
  git push github HEAD
else
  echo "The copy on exokey.top was not made: the site still offers the previous version. Run this part again."
fi
