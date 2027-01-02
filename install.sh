#!/usr/bin/env bash
#
# install.sh — install or update tools of this repository without cloning it.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/bwx-playground/bwx-tools/main/install.sh) hosts-editor
#
# It downloads each tool to ~/.local/share/bwx-tools and keeps one alias per
# tool in ~/.zshrc, together under one header. It shows what it will do and
# asks first. Nothing needs sudo.
#
# BWX_TOOLS_REF   branch, tag or commit to download (default: main)
# For tests: BWX_TOOLS_URL, BWX_TOOLS_DIR and BWX_TOOLS_RC.
set -euo pipefail

# folder | script | alias | how the alias starts it
tools='aws-profile-switcher|aws-profile-switcher.sh|awp|source
hosts-editor|hosts.sh|hosts|bash
ssh-tunnel-resources|ssh-tunnel.sh|ssh_tunnel|bash'

ref="${BWX_TOOLS_REF:-main}"
url="${BWX_TOOLS_URL:-https://raw.githubusercontent.com/bwx-playground/bwx-tools/$ref}"
dir="${BWX_TOOLS_DIR:-$HOME/.local/share/bwx-tools}"
rc="${BWX_TOOLS_RC:-${ZDOTDIR:-$HOME}/.zshrc}"
header='##--------------------------//bwx-tools'

usage() {
  cat <<'EOF'
Usage: install.sh <tool> [tool...]           install or update tools
       install.sh --remove <tool> [tool...]  remove tools and their aliases
Put -y first to skip the question.

Tools:
EOF
  awk -F'|' '{ printf "  %-22s command: %s\n", $1, $3 }' <<<"$tools"
}

die() { echo "Error: $*" >&2; exit 1; }

confirm() {
  local answer=""
  if (( yes )); then return; fi
  read -r -p "Continue? [y/N] " answer || true
  [[ "$answer" == [yY]* ]] || { echo "Cancelled, nothing changed."; exit 1; }
}

# Sets script, name and start for one tool.
find_tool() {
  local row
  row="$(awk -F'|' -v tool="$1" '$1 == tool' <<<"$tools")"
  [[ -n "$row" ]] || die "there is no tool '$1'. Run without arguments to see the list."
  IFS='|' read -r _ script name start <<<"$row"
}

# Each alias ends with this comment. Only these lines are changed or removed, so
# your own lines are safe, also below the header.
marker() { echo "# bwx-tools: $1"; }

# Writes the alias lines that the block should have to $work/aliases, in the order of the list.
plan_aliases() { # plan_aliases install|remove <tool>...
  local action="$1" tool others; shift
  : > "$work/aliases"
  while IFS='|' read -r tool _; do
    if [[ " $* " != *" $tool "* ]]; then
      grep -F "$(marker "$tool")" "$rc" 2>/dev/null >> "$work/aliases" || true
    elif [[ "$action" == install ]]; then
      find_tool "$tool"
      others="$(grep -vF "$(marker "$tool")" "$rc" 2>/dev/null || true)"
      if grep -qE "^[[:space:]]*alias $name=" <<<"$others"; then
        echo "$rc already has your own alias $name, which stays as it is"
      else
        echo "alias $name='$start \"$dir/$tool/$script\"' $(marker "$tool")" >> "$work/aliases"
      fi
    fi
  done <<<"$tools"
}

# Writes the new ~/.zshrc to $work/rc, with the aliases below the header, and shows the difference.
plan_rc() {
  [[ -f "$rc" ]] && cp "$rc" "$work/old" || : > "$work/old"
  awk -v header="$header" -v aliases="$work/aliases" '
    BEGIN { while ((getline line < aliases) > 0) block = block line "\n" }
    /# bwx-tools: [a-z0-9-]+$/ { next }
    { lines[++count] = $0 }
    END {
      for (i = 1; i <= count; i++) {
        if (lines[i] != header || placed) { print lines[i]; continue }
        placed = 1
        # Without aliases the header goes too, unless other lines follow it.
        if (block != "" || (i < count && lines[i + 1] != "")) printf "%s\n%s", header, block
      }
      if (!placed && block != "") printf "%s%s\n%s", (count && lines[count] != "" ? "\n" : ""), header, block
    }' "$work/old" > "$work/rc"
  echo "$rc:"
  if cmp -s "$work/old" "$work/rc"; then echo "  no change"; else
    diff -U0 "$work/old" "$work/rc" | grep -vE '^(---|\+\+\+|@@|\\)' | sed 's/^/  /' || true
  fi
}

write_rc() {
  if cmp -s "$work/old" "$work/rc"; then return; fi
  mkdir -p "$dir"
  # This file can hold private settings, so only you can read the copy.
  (umask 077 && cat "$work/old" > "$dir/zshrc.previous")
  # Write into the existing file, because it can be a link.
  cat "$work/rc" > "$rc"
}

# An incomplete download or an error page must not replace a working tool.
is_complete() { [[ "$(head -c 2 "$1")" == '#!' ]] && bash -n "$1" 2>/dev/null; }

install_tools() {
  local tool
  for tool in "$@"; do
    find_tool "$tool"
    curl -fsSL "$url/$tool/$script" -o "$work/$script" || die "cannot download $tool"
    is_complete "$work/$script" || die "$tool did not arrive complete"
    echo "$tool ($ref) -> $dir/$tool/$script"
  done
  plan_aliases install "$@"
  plan_rc
  confirm
  for tool in "$@"; do
    find_tool "$tool"
    mkdir -p "$dir/$tool"
    cp "$work/$script" "$dir/$tool/$script"
    chmod 755 "$dir/$tool/$script"
  done
  write_rc
  echo "Done. Open a new terminal to use it. To go back: install.sh --remove $*"
}

remove_tools() {
  local tool
  for tool in "$@"; do
    find_tool "$tool"
    [[ -f "$dir/$tool/$script" ]] || die "$tool is not installed in $dir"
    echo "remove $dir/$tool/$script"
  done
  plan_aliases remove "$@"
  plan_rc
  confirm
  for tool in "$@"; do
    find_tool "$tool"
    rm "${dir:?}/${tool:?}/${script:?}"
    rmdir "$dir/$tool" 2>/dev/null || echo "$dir/$tool has other files, which stay"
  done
  write_rc
  echo "Done. Open a new terminal."
}

# Called on the last line, so an incomplete download of this file does nothing.
main() {
  local action=install_tools
  yes=0
  if [[ "${1:-}" == -y ]]; then yes=1; shift; fi
  if [[ "${1:-}" == --remove ]]; then action=remove_tools; shift; fi
  case "${1:-}" in
    ""|-h|--help) usage; return ;;
  esac
  work="$(mktemp -d)"
  trap 'rm -rf "${work:?}"' EXIT
  "$action" "$@"
}

main "$@"
