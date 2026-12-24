#!/usr/bin/env bash
# Runs a build command, and runs it again when it failed because a download was refused.
#
# Gradle fetches from Maven Central and the plugin portal, which answer 429 to the shared
# addresses of hosted runners now and then; Gradle then gives up on that repository for the
# rest of the build. What it had fetched stays in its cache, so the next try goes further.
# Any other failure (a compile error, a signing error) ends at once with the command's status.
#
#   bash tool/ci/retry_downloads.sh flutter build apk --debug
set -uo pipefail

tries="${RETRY_TRIES:-3}"
wait_seconds="${RETRY_WAIT_SECONDS:-90}"
log="$(mktemp)"
trap 'rm -f "$log"' EXIT

for ((try = 1; try <= tries; try++)); do
  "$@" 2>&1 | tee "$log"
  status="${PIPESTATUS[0]}"
  [ "$status" -eq 0 ] && exit 0
  if ! grep -qE 'status code (429|5[0-9][0-9])|Too Many Requests|Read timed out|Connection (reset|refused|timed out)' "$log"; then
    exit "$status"
  fi
  if [ "$try" -eq "$tries" ]; then
    echo "::error::a download was still refused after $tries tries"
    exit "$status"
  fi
  echo "::warning::a download was refused (try $try of $tries); trying again in $wait_seconds seconds"
  sleep "$wait_seconds"
done
