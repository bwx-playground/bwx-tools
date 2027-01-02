#!/usr/bin/env bash
# Tests hosts.sh on a temporary file. It never touches /etc/hosts.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export HOSTS_FILE="$tmp/hosts" HOSTS_BACKUP="$tmp/state/previous"
failed=0

run() { "$here/hosts.sh" "$@" >"$tmp/out" 2>&1 </dev/null; }
expect() { # expect "<what>" "<wanted content of the file>"
  if [[ "$(cat "$HOSTS_FILE")" == "$2" ]]; then echo "PASS  $1"; else echo "FAIL  $1"; diff <(echo "$2") "$HOSTS_FILE"; cat "$tmp/out"; failed=1; fi
}
refuses() { # refuses "<what>" <args>: fails, and leaves the file alone
  local what="$1" before; shift; before="$(cat "$HOSTS_FILE")"
  if run "$@"; then echo "FAIL  $what: was accepted"; failed=1; else expect "$what" "$before"; fi
}

system=$'# a comment\n127.0.0.1\tlocalhost\n255.255.255.255\tbroadcasthost\n::1             localhost'
start="$system"$'\n192.0.2.10  a.example b.example # keep me\n192.0.2.11  c.example\n#192.0.2.12 off.example'
printf '%s' "$start" > "$HOSTS_FILE" # no newline at the end

run list
if [[ "$(awk '{print $1, $2}' "$tmp/out")" == $'192.0.2.10 a.example\n192.0.2.10 b.example\n192.0.2.11 c.example' ]]; then
  echo "PASS  list shows only your names"; else echo "FAIL  list"; cat "$tmp/out"; failed=1; fi

refuses "no answer changes nothing" delete c.example
refuses "add refuses a name with another address" -y add 192.0.2.99 a.example
refuses "a wrong address" -y add 192.0.2.256 d.example
refuses "a wildcard" -y add 192.0.2.13 '*.example'
refuses "a shell character" -y add 192.0.2.13 'd;id'
refuses "delete localhost" -y delete LocalHost
refuses "delete an unknown name" -y delete example
refuses "update an unknown name" -y update d.example 192.0.2.13
refuses "undo without an earlier version" -y undo

run -y add 192.0.2.13 d.example e.example D.example
expect "add two names" "$start"$'\n192.0.2.13  d.example\n192.0.2.13  e.example'
run -y undo
expect "undo" "$start"
run -y undo
expect "undo again brings the change back" "$start"$'\n192.0.2.13  d.example\n192.0.2.13  e.example'
run -y delete d.example E.EXAMPLE
expect "delete two names, in any case" "$start"
run -y update c.example 192.0.2.20
expect "update a name" "${start/192.0.2.11/192.0.2.20}"
run -y update a.example 192.0.2.21
expect "update one of two names on a line" "$system"$'\n192.0.2.10  b.example # keep me\n192.0.2.21  a.example\n192.0.2.20  c.example\n#192.0.2.12 off.example'
run -y add 2001:db8::1 a.example
run -y update a.example 192.0.2.22
expect "IPv4 and IPv6 of one name stay apart" "$system"$'\n192.0.2.10  b.example # keep me\n192.0.2.22  a.example\n192.0.2.20  c.example\n#192.0.2.12 off.example\n2001:db8::1  a.example'
run -y delete a.example
expect "delete removes both" "$system"$'\n192.0.2.10  b.example # keep me\n192.0.2.20  c.example\n#192.0.2.12 off.example'

(( failed )) && { echo "RESULT: failed"; exit 1; }
echo "RESULT: all tests passed"
