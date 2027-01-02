#!/usr/bin/env bash
# ssh_tunnel: open a persistent SSH tunnel to any TCP resource reachable
# through a bastion/jump host -- a database (MySQL, Postgres, ...), Redis,
# an internal API, whatever. The tunnel stays open in the background so you
# can point your own client at it. Re-running the command for the same
# local port automatically closes any tunnel it previously opened there
# before opening a fresh one, so it's safe to re-run when switching targets
# (e.g. dev -> uat).
#
# Usage:
#   ssh_tunnel <ssh_user@host> <remote_port> [remote_host] [ssh_key_path]
#   ssh_tunnel --status [local_port]
#   ssh_tunnel --stop [local_port]
#   ssh_tunnel -h | --help
#
# Arguments:
#   ssh_user@host   SSH target for the bastion/jump host, e.g. deploy@10.0.0.5
#   remote_port     Port of the resource, as seen from the bastion
#                   (e.g. 3306 mysql, 5432 postgres, 6379 redis)
#   remote_host     Optional host of the resource, as seen from the bastion
#                   (default: 127.0.0.1, i.e. the resource runs on the
#                   bastion itself). Override this when the resource is a
#                   separate host the bastion can reach but you can't --
#                   e.g. a managed DB/cache endpoint on an internal network.
#   ssh_key_path    Optional path to an SSH private key
#
# Environment overrides:
#   SSH_TUNNEL_LOCAL_PORT   Local port to bind the tunnel to
#                           (default: same as remote_port)
#
# Examples:
#   ssh_tunnel deploy@bastion-dev 3306                                   # mysql on the bastion itself
#   ssh_tunnel deploy@bastion-dev 6379                                   # redis on the bastion itself
#   ssh_tunnel deploy@bastion-dev 5432 10.0.4.20                         # postgres on another internal host
#   ssh_tunnel deploy@bastion-dev 3306 my-db.internal ~/.ssh/id_bastion  # + a specific SSH key
#   SSH_TUNNEL_LOCAL_PORT=3308 ssh_tunnel deploy@bastion-uat 3306        # keep dev + uat tunnels side by side
#   SSH_TUNNEL_LOCAL_PORT=63306 ssh_tunnel deploy@bastion-dev 53306 127.0.0.1 ~/.ssh/id_bastion
#                                                                         # custom local port + a specific SSH key --
#                                                                         # remote_host must be given explicitly (even
#                                                                         # as its default 127.0.0.1) to reach the
#                                                                         # ssh_key_path slot after it
#   ssh_tunnel --status                                                  # check the tunnel on SSH_TUNNEL_LOCAL_PORT
#   ssh_tunnel --status 3308                                             # check the tunnel on a specific local port
#   ssh_tunnel --stop                                                    # close the tunnel on SSH_TUNNEL_LOCAL_PORT
#   ssh_tunnel --stop 3308                                               # close the tunnel on a specific local port
#
# Then connect with whatever client fits the resource, e.g.:
#   mycli -h 127.0.0.1 -P 3307 -u <db_user> -p <db_pass> <db_name>
#   redis-cli -h 127.0.0.1 -p 6379
function ssh_tunnel() {
    local USAGE
    USAGE=$(cat <<'EOF'
Usage: ssh_tunnel <ssh_user@host> <remote_port> [remote_host] [ssh_key_path]
       ssh_tunnel --status [local_port]
       ssh_tunnel --stop [local_port]

Opens a persistent SSH tunnel to any TCP resource reachable through a
bastion/jump host -- a database, Redis, an internal API, whatever -- and
leaves it running in the background so you can point your own client at it.
Re-running for the same local port closes any tunnel this command
previously opened there before opening a fresh one.

Arguments:
  ssh_user@host   SSH target for the bastion/jump host, e.g. deploy@10.0.0.5
  remote_port     Port of the resource, as seen from the bastion
  remote_host     Optional host of the resource, as seen from the bastion
                  (default: 127.0.0.1, i.e. the resource runs on the
                  bastion itself; override for a separate host the bastion
                  can reach, e.g. a managed DB/cache endpoint)
  ssh_key_path    Optional path to an SSH private key

Environment overrides:
  SSH_TUNNEL_LOCAL_PORT   Local port to bind the tunnel to
                          (default: same as remote_port)

Examples:
  ssh_tunnel deploy@bastion-dev 3306
  ssh_tunnel deploy@bastion-dev 6379
  ssh_tunnel deploy@bastion-dev 5432 10.0.4.20
  ssh_tunnel deploy@bastion-dev 3306 my-db.internal ~/.ssh/id_bastion
  SSH_TUNNEL_LOCAL_PORT=3308 ssh_tunnel deploy@bastion-uat 3306
  SSH_TUNNEL_LOCAL_PORT=63306 ssh_tunnel deploy@bastion-dev 53306 127.0.0.1 ~/.ssh/id_bastion
      # custom local port + a specific SSH key -- remote_host must be given
      # explicitly (even as its default 127.0.0.1) to reach the ssh_key_path
      # slot after it
  ssh_tunnel --status
  ssh_tunnel --status 3308
  ssh_tunnel --stop
  ssh_tunnel --stop 3308

Then connect with whatever client fits the resource, e.g.:
  mycli -h 127.0.0.1 -P 3307 -u <db_user> -p <db_pass> <db_name>
  redis-cli -h 127.0.0.1 -p 6379
EOF
)

    if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
        echo "$USAGE"
        return 0
    fi

    local TMPBASE="${TMPDIR:-/tmp}"
    TMPBASE="${TMPBASE%/}"

    if [ "$1" = "--status" ]; then
        local LOCAL_PORT=${2:-${SSH_TUNNEL_LOCAL_PORT:-}}
        if [ -z "$LOCAL_PORT" ]; then
            echo "❌ Error: local_port is required (no fixed default across resource types)." >&2
            echo "   Pass it explicitly: ssh_tunnel --status <local_port>" >&2
            echo "   ...or export SSH_TUNNEL_LOCAL_PORT to set a session default." >&2
            return 1
        fi
        local CTRL_SOCK="${TMPBASE}/.ssh_tunnel_ctrl_${LOCAL_PORT}"
        local META="${CTRL_SOCK}.meta"
        local check_out
        if [ -S "$CTRL_SOCK" ] && check_out=$(ssh -S "$CTRL_SOCK" -O check localhost 2>&1); then
            local pid meta_host meta_rport meta_rhost meta_ts
            pid=$(echo "$check_out" | grep -oE 'pid=[0-9]+' | cut -d= -f2)
            if [ -f "$META" ]; then
                read -r meta_host meta_rport meta_rhost meta_ts < "$META"
            fi
            echo "✅ Tunnel active on local port ${LOCAL_PORT} (ssh pid ${pid:-unknown})"
            echo "   127.0.0.1:${LOCAL_PORT} -> ${meta_host:-<unknown host>} -> ${meta_rhost:-<unknown>}:${meta_rport:-<unknown>} (opened ${meta_ts:-unknown})"
        elif [ -S "$CTRL_SOCK" ]; then
            echo "⚠️  Stale control socket found for local port ${LOCAL_PORT} (no live tunnel)."
            echo "   Run 'ssh_tunnel --stop ${LOCAL_PORT}' to clean it up."
        else
            echo "ℹ️  No tunnel found on local port ${LOCAL_PORT}."
        fi
        return 0
    fi

    if [ "$1" = "--stop" ]; then
        local LOCAL_PORT=${2:-${SSH_TUNNEL_LOCAL_PORT:-}}
        if [ -z "$LOCAL_PORT" ]; then
            echo "❌ Error: local_port is required (no fixed default across resource types)." >&2
            echo "   Pass it explicitly: ssh_tunnel --stop <local_port>" >&2
            echo "   ...or export SSH_TUNNEL_LOCAL_PORT to set a session default." >&2
            return 1
        fi
        local CTRL_SOCK="${TMPBASE}/.ssh_tunnel_ctrl_${LOCAL_PORT}"
        if [ -S "$CTRL_SOCK" ] && ssh -S "$CTRL_SOCK" -O exit localhost 2>/dev/null; then
            echo "🧹 Closed tunnel on local port ${LOCAL_PORT}."
        else
            echo "ℹ️  No active tunnel found on local port ${LOCAL_PORT}."
        fi
        rm -f "$CTRL_SOCK" "${CTRL_SOCK}.meta" 2>/dev/null
        return 0
    fi

    if [ $# -lt 2 ]; then
        echo "❌ Error: missing required argument(s). Need at least <ssh_user@host> <remote_port>." >&2
        echo "$USAGE" >&2
        return 1
    fi

    local SSH_TARGET=$1
    local REMOTE_PORT=$2
    local REMOTE_HOST=${3:-127.0.0.1}
    local SSH_KEY=$4
    local LOCAL_PORT=${SSH_TUNNEL_LOCAL_PORT:-$REMOTE_PORT}
    local CTRL_SOCK="${TMPBASE}/.ssh_tunnel_ctrl_${LOCAL_PORT}"
    local -a SSH_OPTS=(-N -f -M -S "$CTRL_SOCK" -o ExitOnForwardFailure=yes)

    if [ -n "$SSH_KEY" ]; then
        if [ -f "$SSH_KEY" ]; then
            SSH_OPTS+=(-i "$SSH_KEY")
            echo "🔑 Using SSH key: $SSH_KEY"
        else
            echo "❌ Error: SSH key file not found at '$SSH_KEY'" >&2
            return 1
        fi
    fi

    # Safe re-run: close any tunnel this command previously left open on this
    # local port before opening a new one.
    if [ -S "$CTRL_SOCK" ]; then
        echo "🧹 Found an existing tunnel on local port ${LOCAL_PORT}, closing it first..."
        ssh -S "$CTRL_SOCK" -O exit localhost 2>/dev/null
        rm -f "$CTRL_SOCK" "${CTRL_SOCK}.meta" 2>/dev/null
    fi

    if lsof -t -i:"${LOCAL_PORT}" >/dev/null 2>&1; then
        echo "❌ Error: local port ${LOCAL_PORT} is still in use by another process. Set SSH_TUNNEL_LOCAL_PORT to use a different one, or free it manually." >&2
        return 1
    fi

    echo "🔌 Opening tunnel to ${SSH_TARGET} (${REMOTE_HOST}:${REMOTE_PORT} -> local ${LOCAL_PORT})..."
    if ! ssh "${SSH_OPTS[@]}" -L "${LOCAL_PORT}:${REMOTE_HOST}:${REMOTE_PORT}" "$SSH_TARGET"; then
        echo "❌ Error: failed to establish SSH tunnel to ${SSH_TARGET}" >&2
        return 1
    fi

    echo "${SSH_TARGET} ${REMOTE_PORT} ${REMOTE_HOST} $(date '+%Y-%m-%dT%H:%M:%S%z')" > "${CTRL_SOCK}.meta"

    echo "✅ Tunnel is up: 127.0.0.1:${LOCAL_PORT} -> ${SSH_TARGET} -> ${REMOTE_HOST}:${REMOTE_PORT} (remote)"
    echo "   Connect with whatever client fits the resource, e.g. mycli / psql / redis-cli, pointed at 127.0.0.1:${LOCAL_PORT}"
    echo "   Check it later with: ssh_tunnel --status ${LOCAL_PORT}"
    echo "   Close it later with: ssh_tunnel --stop ${LOCAL_PORT}"
}

# Run immediately when this file is executed directly (e.g. `bash ssh-tunnel.sh <args>`,
# such as from a shell alias pointed at this script's path). If instead this file is
# sourced (e.g. from .zshrc), only the function is defined -- call it later as
# `ssh_tunnel ...` directly in your shell. Unlike a tool that must export state into the
# calling shell, this one's state lives in the background ssh process and its control
# socket on disk, so it doesn't need to be sourced on every call to work correctly.
if ! (return 0 2>/dev/null); then
    ssh_tunnel "$@"
fi
