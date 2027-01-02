#!/usr/bin/env bash
#
# install.sh — install or update tools of this repository without cloning it.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/bwx-playground/bwx-tools/main/install.sh) hosts-editor
#
# It downloads each tool to ~/.local/share/bwx-tools and adds one alias to
# ~/.zshrc. It shows what it will do and asks first. Nothing needs sudo.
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

# The comment marks the lines that this script may remove.
marker() { echo "# bwx-tools: $1"; }

# An incomplete download or an error page must not replace a working tool.
is_complete() { [[ "$(head -c 2 "$1")" == '#!' ]] && bash -n "$1" 2>/dev/null; }

install_tools() {
  local tool line
  for tool in "$@"; do
    find_tool "$tool"
    curl -fsSL "$url/$tool/$script" -o "$work/$script" || die "cannot download $tool"
    is_complete "$work/$script" || die "$tool did not arrive complete"
    echo "$tool ($ref) -> $dir/$tool/$script"
    if [[ -f "$rc" ]] && grep -qF "$(marker "$tool")" "$rc"; then
      echo "  alias $name is already in $rc"
    elif [[ -f "$rc" ]] && grep -qE "^[[:space:]]*alias $name=" "$rc"; then
      echo "  $rc already has another alias $name, which stays as it is"
    else
      line="alias $name='$start \"$dir/$tool/$script\"' $(marker "$tool")"
      echo "  new line in $rc: $line"
      echo "$line" >> "$work/aliases"
    fi
  done
  confirm
  for tool in "$@"; do
    find_tool "$tool"
    mkdir -p "$dir/$tool"
    cp "$work/$script" "$dir/$tool/$script"
    chmod 755 "$dir/$tool/$script"
  done
  if [[ -f "$work/aliases" ]]; then
    # Start on a new line, also when the file does not end with one.
    if [[ -s "$rc" && -n "$(tail -c 1 "$rc")" ]]; then echo >> "$rc"; fi
    cat "$work/aliases" >> "$rc"
  fi
  echo "Done. Open a new terminal to use it. To go back: install.sh --remove $*"
}

remove_tools() {
  local tool
  for tool in "$@"; do
    find_tool "$tool"
    [[ -f "$dir/$tool/$script" ]] || die "$tool is not installed in $dir"
    echo "remove $dir/$tool/$script"
    if [[ -f "$rc" ]]; then grep -F "$(marker "$tool")" "$rc" | sed "s|^|remove from $rc: |" || true; fi
  done
  confirm
  for tool in "$@"; do
    find_tool "$tool"
    rm "${dir:?}/${tool:?}/${script:?}"
    rmdir "$dir/$tool" 2>/dev/null || echo "$dir/$tool has other files, which stay"
    if [[ -f "$rc" ]]; then
      grep -vF "$(marker "$tool")" "$rc" > "$work/rc" || true
      # Write into the existing file, because it can be a link.
      cmp -s "$work/rc" "$rc" || cat "$work/rc" > "$rc"
    fi
  done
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
