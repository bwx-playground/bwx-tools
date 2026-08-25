#!/usr/bin/env bash
#
# aws-profile-switcher.sh — switch AWS_PROFILE for the current shell.
#
# Must be SOURCED, not executed: a script run as `./aws-profile-switcher.sh`
# only changes env vars in the subshell it runs in, which is gone the
# moment the script exits — the parent shell never sees AWS_PROFILE change.
#
# Usage:
#   source aws-profile-switcher.sh <profile_name>   # switch to <profile_name>
#   source aws-profile-switcher.sh list             # list known profiles
#   source aws-profile-switcher.sh                  # show usage + current profile
#
# Recommended ~/.zshrc alias (note the `source`, not just the path):
#   alias awp='source ~/path/to/bwx-tools/aws-profile-switcher/aws-profile-switcher.sh'
#
# Profiles are read from $AWS_CONFIG_FILE (default ~/.aws/config) and
# $AWS_SHARED_CREDENTIALS_FILE (default ~/.aws/credentials) — the same
# files the AWS CLI itself uses. No aws CLI dependency.

_awp_sourced=0
if [ -n "${ZSH_EVAL_CONTEXT:-}" ]; then
  case $ZSH_EVAL_CONTEXT in *:file) _awp_sourced=1 ;; esac
elif [ -n "${BASH_SOURCE:-}" ]; then
  [ "${BASH_SOURCE[0]}" != "${0}" ] && _awp_sourced=1
fi

_awp_config="${AWS_CONFIG_FILE:-$HOME/.aws/config}"
_awp_creds="${AWS_SHARED_CREDENTIALS_FILE:-$HOME/.aws/credentials}"
_awp_arg="$1"
_awp_rc=0

_awp_list() {
  {
    [ -f "$_awp_config" ] && grep -E '^\[(profile .+|default)\]' "$_awp_config" | sed -E 's/^\[(profile )?//; s/\]$//'
    [ -f "$_awp_creds" ] && grep -E '^\[.+\]$' "$_awp_creds" | sed -E 's/^\[//; s/\]$//'
  } | sort -u
}

if [ -z "$_awp_arg" ] || [ "$_awp_arg" = "-h" ] || [ "$_awp_arg" = "--help" ]; then
  echo "Usage: awp <profile_name> | list"
  echo "Current AWS_PROFILE: ${AWS_PROFILE:-<unset, using 'default'>}"

elif [ "$_awp_arg" = "list" ]; then
  _awp_found="$(_awp_list)"
  if [ -z "$_awp_found" ]; then
    echo "No profiles found in $_awp_config or $_awp_creds"
  else
    while IFS= read -r _awp_p; do
      if [ "$_awp_p" = "${AWS_PROFILE:-default}" ]; then
        echo "* $_awp_p (current)"
      else
        echo "  $_awp_p"
      fi
    done <<EOF
$_awp_found
EOF
  fi

elif _awp_list | grep -Fxq "$_awp_arg"; then
  export AWS_PROFILE="$_awp_arg"
  if [ "$_awp_sourced" = 1 ]; then
    echo "AWS_PROFILE set to '$_awp_arg'"
  else
    echo "Warning: run with 'source', not executed directly — AWS_PROFILE only changed in this subshell and is already gone." >&2
    echo "Use:  source $0 $_awp_arg" >&2
  fi

else
  echo "Error: no profile named '$_awp_arg' in $_awp_config or $_awp_creds" >&2
  echo "Available profiles:" >&2
  _awp_list | sed 's/^/  /' >&2
  _awp_rc=1
fi

unset -f _awp_list
unset _awp_config _awp_creds _awp_arg _awp_found _awp_p

if [ "$_awp_sourced" = 1 ]; then
  unset _awp_sourced
  return "$_awp_rc"
fi
unset _awp_sourced
exit "$_awp_rc"
