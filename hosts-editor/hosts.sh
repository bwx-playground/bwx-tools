#!/usr/bin/env bash
#
# hosts.sh — list, add, update and delete names in /etc/hosts.
#
# Every change shows a diff and asks first. The file from before the last
# change is kept, so `undo` can bring it back. Names of the system
# (localhost, broadcasthost) are never changed.
#
# Recommended ~/.zshrc alias:
#   alias hosts='~/path/to/bwx-tools/hosts-editor/hosts.sh'
#
# For tests: HOSTS_FILE and HOSTS_BACKUP use other files.
set -euo pipefail

file="${HOSTS_FILE:-/etc/hosts}"
backup="${HOSTS_BACKUP:-$HOME/.local/state/hosts-editor/previous}"
yes=0

usage() {
  cat <<'EOF'
Usage: hosts list                       show your names
       hosts add <ip> <name> [name...]  add names
       hosts update <name> <new-ip>     change the address of a name
       hosts delete <name> [name...]    delete names
       hosts undo                       go back to before the last change
Put -y first to skip the question: hosts -y delete <name>
EOF
}

die() { echo "Error: $*" >&2; exit 1; }

check_ip() {
  local part
  if [[ "$1" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]]; then
    for part in "${BASH_REMATCH[@]:1}"; do
      (( 10#$part <= 255 )) || die "'$1' is not an IP address"
    done
  else
    [[ "$1" == *:*:* && "$1" =~ ^[0-9A-Fa-f:.]+(%[A-Za-z0-9]+)?$ ]] || die "'$1' is not an IP address"
  fi
}

check_name() {
  [[ "$1" != *"*"* ]] || die "'$1': the hosts file cannot use *. Add each name."
  [[ "$1" =~ ^[A-Za-z0-9_]([A-Za-z0-9_-]*[A-Za-z0-9_])?(\.[A-Za-z0-9_]([A-Za-z0-9_-]*[A-Za-z0-9_])?)*$ ]] \
    || die "'$1' is not a host name"
  [[ ! "$1" =~ ^[0-9.]+$ ]] || die "'$1' is an address, not a name"
  case "$(tr '[:upper:]' '[:lower:]' <<<"$1")" in
    localhost|broadcasthost) die "'$1' belongs to the system" ;;
  esac
}

# Prints "<ip> <name>" for each name, without the names of the system.
entries() {
  awk '{ sub(/#.*/, "") } { for (i = 2; i <= NF; i++) if (tolower($i) !~ /^(localhost|broadcasthost)$/) print $1, $i }' "$file"
}

# Prints the address of a name. The second argument is an address of the same kind (IPv4 or IPv6).
address_of() {
  entries | awk -v name="$1" -v like="${2:-}" \
    'tolower($2) == tolower(name) && (like == "" || (like ~ /:/) == ($1 ~ /:/)) { print $1; exit }'
}

# Prints the file without the given names. With an address, the first match gets that address instead,
# and only addresses of the same kind are touched. Every other line stays exactly as it is.
without() { # without "<names>" [new-ip]
  awk -v names="$1" -v ip="${2:-}" '
    BEGIN { n = split(tolower(names), list, " "); for (i = 1; i <= n; i++) drop[list[i]] = 1 }
    {
      raw = $0; comment = ""
      if (at = index($0, "#")) { comment = " " substr($0, at); $0 = substr($0, 1, at - 1) }
      kept = ""; found = ""
      for (i = 2; i <= NF; i++) if (tolower($i) in drop) found = $i; else kept = kept " " $i
      if (found == "" || (ip != "" && (ip ~ /:/) != ($1 ~ /:/))) { print raw; next }
      if (kept != "") print $1 " " kept comment
      if (ip != "" && !done++) print ip "  " found (kept == "" ? comment : "")
    }' "$file"
}

# Shows the difference, asks, keeps the old file and writes the new one.
apply() {
  local new="$1" old="$work/old" answer
  cp "$file" "$old"
  if cmp -s "$old" "$new"; then echo "Nothing to change."; return; fi
  diff -U0 "$old" "$new" | grep -vE '^(---|\+\+\+|@@)' || true
  if (( ! yes )); then
    read -r -p "Write this to $file? [y/N] " answer || true
    [[ "$answer" == [yY]* ]] || { echo "Cancelled, nothing changed."; exit 1; }
  fi
  cmp -s "$old" "$file" || die "$file changed in the meantime. Try again."
  mkdir -p "$(dirname "$backup")"
  # cp into the existing file keeps its owner and rights.
  if [[ -w "$file" ]]; then cp "$new" "$file"; else sudo cp "$new" "$file"; fi
  cp "$old" "$backup"
  if [[ "$file" == /etc/hosts && "$(uname)" == Darwin ]]; then
    sudo dscacheutil -flushcache && sudo killall -HUP mDNSResponder || echo "Could not clear the DNS cache." >&2
  fi
  echo "Done. To go back: hosts undo"
}

if [[ "${1:-}" == -y ]]; then yes=1; shift; fi
command="${1:-}"
[[ $# -eq 0 ]] || shift
[[ -r "$file" ]] || die "cannot read $file"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

case "$command" in
  list)
    [[ $# -eq 0 ]] || die "list needs nothing else"
    found="$(entries)"
    if [[ -n "$found" ]]; then awk '{ printf "%-20s %s\n", $1, $2 }' <<<"$found"; else echo "No names yet."; fi
    ;;
  add)
    [[ $# -ge 2 ]] || die "use: hosts add <ip> <name> [name...]"
    ip="$1"; shift
    check_ip "$ip"
    # Start on a new line, also when the file does not end with one.
    awk 1 "$file" > "$work/new"
    for name in "$@"; do
      check_name "$name"
      current="$(address_of "$name" "$ip")"
      if [[ "$current" == "$ip" ]]; then echo "$name already has $ip"; continue; fi
      [[ -z "$current" ]] || die "$name already has $current. Use: hosts update $name $ip"
      grep -qixF "$ip  $name" "$work/new" || echo "$ip  $name" >> "$work/new"
    done
    apply "$work/new"
    ;;
  update)
    [[ $# -eq 2 ]] || die "use: hosts update <name> <new-ip>"
    check_name "$1"; check_ip "$2"
    current="$(address_of "$1" "$2")"
    [[ -n "$current" ]] || die "$1 is not in the file. Use: hosts add $2 $1"
    if [[ "$current" == "$2" ]]; then echo "$1 already has $2"; exit 0; fi
    without "$1" "$2" > "$work/new"
    apply "$work/new"
    ;;
  delete)
    [[ $# -ge 1 ]] || die "use: hosts delete <name> [name...]"
    for name in "$@"; do
      check_name "$name"
      [[ -n "$(address_of "$name")" ]] || die "$name is not in the file"
    done
    without "$*" > "$work/new"
    apply "$work/new"
    ;;
  undo)
    [[ $# -eq 0 ]] || die "undo needs nothing else"
    [[ -f "$backup" ]] || die "there is no earlier version yet"
    cp "$backup" "$work/new"
    apply "$work/new"
    ;;
  ""|-h|--help|help) usage ;;
  *) usage >&2; exit 1 ;;
esac
