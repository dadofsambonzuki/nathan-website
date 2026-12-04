#!/usr/bin/env bash
# Deploy recipe for nathan.day.ag: a Hugo site built from fetched Nostr events.
#
# Run by the host deploy watcher (nostr-deploy-watch) after it fast-forwards
# this checkout to the tip published on Nostr. The watcher owns pulling from the
# GRASP servers, the public-URL inventory and the post-deploy URL check; this
# file owns everything specific to building and publishing the site.
#
# It replaces scripts/deploy.sh, which ran `git pull --rebase=false` itself. The
# watcher already fetches every listed server and fast-forwards, and a pull from
# in here re-introduced the failure mode where git consults only the first origin
# URL and aborts on a stale ref.
#
# Contract:
#   - runs as the deploy user, with the repository root as the working directory
#   - exits non-zero on any failure, so the watcher records a failed deploy
#   - leaves no tracked file modified: a dirty checkout cannot be fast-forwarded
set -euo pipefail

cd "$(dirname "$0")/.."

APP=nathan-website
PROD_DIR=/var/www/nathan.day.ag
log() { printf '[%s] %s\n' "$APP" "$*"; }

# Tracked files only: an untracked build artefact or helper script sits happily
# there and does not stop git taking the tip, so it is not a reason to refuse.
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  log "refusing to deploy: the checkout has modified tracked files"
  git status --porcelain --untracked-files=no
  exit 1
fi

log "building $(git rev-parse --short HEAD)"

# A clone made without --recurse-submodules has an empty themes/hugo-coder, and
# Hugo then exits 0 having written zero-byte pages - the rsync below would
# replace the live site with nothing. Fetch the theme when it is missing.
if [ ! -f themes/hugo-coder/theme.toml ]; then
  log "theme submodule missing; initialising it"
  git submodule update --init --recursive
fi

python3 scripts/fetch_nostr_events.py

# Resolving npub/nprofile mentions to profile names needs the relays. A failure
# must not block the deploy: the templates fall back to a shortened identifier.
python3 scripts/resolve_nostr_mentions.py --verbose \
  || log "mention resolution failed; keeping the cached names"

hugo --minify

# The same missing-theme build also leaves a public/ full of 0-byte pages, and
# hugo still exits 0. Check the output rather than the exit code, so a broken
# build fails the deploy instead of emptying the live site.
if [ ! -s public/index.html ] || [ -n "$(find public -name index.html -size 0 -print -quit)" ]; then
  log "refusing to deploy: the build produced empty pages"
  find public -name index.html -size 0 | head -5
  exit 1
fi

log "rsyncing public/ to ${PROD_DIR}"
# No sudo. The web root belongs to the deploy user, and this recipe runs from a
# systemd oneshot with no TTY, so `sudo` here is not a prompt a person can
# answer - it aborts with "pam_unix(sudo:auth): auth could not identify password
# for [ubuntu]" and the site keeps serving the previous build. Keep the recipe
# free of privilege it does not need; if the web root ever stops being writable
# by the deploy user, that is an ownership problem to fix on the host, not a
# reason to reach for sudo here.
rsync -a --delete public/ "${PROD_DIR}/"

log "deployed $(git rev-parse --short HEAD)"
