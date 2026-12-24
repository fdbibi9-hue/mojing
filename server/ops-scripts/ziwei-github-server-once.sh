#!/bin/sh
LOCK=/run/ziwei-github-server.lock
flock -n "$LOCK" /usr/local/sbin/ziwei-github-sync.py server
rc=$?
if [ "$rc" -eq 1 ]; then
  if flock -n "$LOCK" true 2>/dev/null; then exit 1; else exit 0; fi
fi
exit "$rc"
