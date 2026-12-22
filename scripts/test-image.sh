#!/usr/bin/env bash
# Exercise the actual entrypoint without starting the service or touching a DB.
set -euo pipefail
image=$1
version=$2
volume=$(docker volume create)
trap 'docker volume rm "$volume" >/dev/null' EXIT
persistent=(-v "$volume:/app/bin" -e SUB2API_PATCHED_MODE=persistent)
check_version() {
  docker run --rm "$@" "$image" -version 2>&1 | grep -F "Sub2API $version ("
}
check_version
if docker run --rm -e SUB2API_PATCHED_MODE=persistent "$image" -version; then
  echo "persistent mode succeeded with no mount" >&2
  exit 1
fi
check_version "${persistent[@]}"
# Inode must survive recreation, not be reseeded from the image.
docker run --rm "${persistent[@]}" "$image" sh -ec '
  test "$(id -u)" != 0
  test ! -w /app
  test -w /app/bin
  cmp /app/sub2api /app/bin/sub2api
  ln /app/bin/sub2api /app/bin/first
'
check_version "${persistent[@]}"
docker run --rm "${persistent[@]}" "$image" sh -ec '
  test "$(stat -c %i /app/bin/first)" = "$(stat -c %i /app/bin/sub2api)"
  mv /app/bin/sub2api /app/bin/sub2api.backup
'
if check_version "${persistent[@]}"; then
  echo "unexpected fallback after interrupted upgrade" >&2
  exit 1
fi
check_version -v "$volume:/app/bin" -e SUB2API_PATCHED_MODE=image
