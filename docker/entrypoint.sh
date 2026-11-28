#!/bin/sh
# Prepares the volume, then runs nginx and the board side by side. If either stops, the
# container exits and Fly restarts the machine.
set -eu

mkdir -p /data/storage/keys /data/storage/logs /data/storage/doors
cd /board

php carrier migrate --seed

# The sysop exists before anyone can call, so no caller becomes sysop by applying first.
if [ -n "${SYSOP_PASSWORD:-}" ]; then
    php carrier user:create "${SYSOP_HANDLE:-Sysop}" --sysop --password="${SYSOP_PASSWORD}" >/dev/null 2>&1 || true
fi

nginx -g 'daemon off;' &
NGINX_PID=$!

php carrier serve &
BOARD_PID=$!

trap 'kill -TERM "$BOARD_PID" "$NGINX_PID" 2>/dev/null; wait' TERM INT

# Whichever stops first takes the container down.
while kill -0 "$BOARD_PID" 2>/dev/null && kill -0 "$NGINX_PID" 2>/dev/null; do
    sleep 2
done

kill -TERM "$BOARD_PID" "$NGINX_PID" 2>/dev/null || true
wait
exit 1
