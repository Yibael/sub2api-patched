#!/bin/sh
set -eu

# Called by the upstream entrypoint *after* su-exec. Preserve command overrides.
case "${1:-}" in
    /app/sub2api|sub2api) shift ;;
    ""|-*) ;;
    *) exec "$@" ;;
esac

case "${SUB2API_PATCHED_MODE:-image}" in
    image) exec /app/sub2api "$@" ;;
    persistent) ;;
    *) echo "Expected SUB2API_PATCHED_MODE=image or persistent" >&2; exit 1 ;;
esac

if [ "$(id -u)" = 0 ]; then
    echo "Refusing to execute a writable binary as root" >&2
    exit 1
fi
if ! awk '$5 == "/app/bin" { ok=1 } END { exit !ok }' /proc/self/mountinfo; then
    echo "Persistent updates require a dedicated volume mounted at /app/bin" >&2
    exit 1
fi

cd /app/bin
if [ ! -w . ]; then
    echo "/app/bin must be writable by uid $(id -u)" >&2
    exit 1
fi
# Never silently downgrade after an interrupted swap or a damaged volume.
if [ ! -e sub2api ] && [ ! -L sub2api ] && [ ! -e .initialized ] && [ ! -e sub2api.backup ]; then
    tmp=$(mktemp .seed.XXXXXX)
    trap 'rm -f "$tmp"' EXIT
    cp /app/sub2api "$tmp"
    chmod 755 "$tmp"
    mv "$tmp" sub2api
    trap - EXIT
fi
if [ -L sub2api ] || [ ! -f sub2api ] || [ ! -x sub2api ] ||
    [ "$(./sub2api -graceful-check)" != "sub2api-graceful-v1" ]; then
    echo "Invalid saved program; inspect /app/bin or explicitly select image mode" >&2
    exit 1
fi
touch .initialized
cd /app
exec /app/bin/sub2api "$@"
