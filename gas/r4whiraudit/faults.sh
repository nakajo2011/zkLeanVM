#!/bin/sh
# Fault injection for the round-4 WHIR audit: the author's 16 faults (gas/r4whir/faults.py, prefix a:) and the
# audit's own (gas/r4whiraudit/faults.py, prefix m:), three at a time, each in a scratch copy (fault_one.sh).
# Run from the worktree root; containers only. Args: fault ids (default: all of both lists).
IDS="$*"
docker compose -f docker-compose.gas.yml run --rm -T gas '
IDS="'"$IDS"'"
[ -n "$IDS" ] || IDS="$(python3 -I /work/gas/r4whir/faults.py list | cut -d" " -f1 | sed "s/^/a:/") $(python3 -I /work/gas/r4whiraudit/faults.py list | cut -d" " -f1 | sed "s/^/m:/")"
echo $IDS | tr " " "\n" | xargs -P 3 -n 1 sh /work/gas/r4whiraudit/fault_one.sh'
