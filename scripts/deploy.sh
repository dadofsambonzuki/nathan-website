#!/bin/bash
# Kept so existing callers keep working - the VPS cron job in
# /etc/cron.d/nathan-website, and anyone following AGENTS.md. The deploy steps
# now live in deploy/recipe.sh, which the deploy watcher also runs.
#
# This script no longer pulls. The watcher fetches every listed GRASP server and
# fast-forwards before running the recipe, and a pull from in here re-introduced
# the failure mode where git consults only the first origin URL and aborts on a
# stale ref.
set -euo pipefail

exec "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/deploy/recipe.sh" "$@"
