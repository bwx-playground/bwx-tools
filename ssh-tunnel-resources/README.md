# ssh-tunnel-resources

Open a persistent SSH local-port-forward tunnel to any TCP resource sitting
behind a bastion/jump host — MySQL, Postgres, Redis, an internal API,
whatever. The tunnel runs in the background (via SSH's `ControlMaster`)
so you keep using your terminal, and point your own client at
`127.0.0.1:<local_port>`.

## Setup

Add to `~/.zshrc` (this one can be **sourced once**, unlike a tool that
needs to mutate your shell's env on every call — its state lives in the
background `ssh` process and its control socket on disk, not in shell
variables):

```sh
source ~/path/to/bwx-tools/ssh-tunnel-resources/ssh-tunnel.sh
```

That defines an `ssh_tunnel` shell function you can call directly. (You
can also run the file standalone, e.g. via an alias to its path, without
sourcing — see the comment at the bottom of the script.)

## Usage

```sh
ssh_tunnel <ssh_user@host> <remote_port> [remote_host] [ssh_key_path]
ssh_tunnel --status [local_port]
ssh_tunnel --stop [local_port]
ssh_tunnel -h | --help
```

- `remote_port` — the resource's port, as seen from the bastion (3306
  mysql, 5432 postgres, 6379 redis, ...).
- `remote_host` — the resource's host, as seen from the bastion. Defaults
  to `127.0.0.1`, i.e. the resource runs on the bastion itself. Override
  it when the resource is a *separate* host the bastion can reach but you
  can't directly — e.g. a managed DB/cache endpoint on an internal
  network the bastion sits in front of.
- Local port defaults to the same number as `remote_port`. Override with
  `SSH_TUNNEL_LOCAL_PORT` to run more than one tunnel at once (e.g. dev +
  uat) or to dodge a local port collision.
- `--status`/`--stop` need to know which local port to look at, and there's
  no single sensible default across resource types — pass it explicitly,
  or export `SSH_TUNNEL_LOCAL_PORT` for the session.

## Examples

```sh
ssh_tunnel deploy@bastion-dev 3306                                   # mysql on the bastion itself
ssh_tunnel deploy@bastion-dev 6379                                   # redis on the bastion itself
ssh_tunnel deploy@bastion-dev 5432 10.0.4.20                         # postgres on another internal host
ssh_tunnel deploy@bastion-dev 3306 my-db.internal ~/.ssh/id_bastion  # + a specific SSH key

SSH_TUNNEL_LOCAL_PORT=3308 ssh_tunnel deploy@bastion-uat 3306        # dev + uat tunnels side by side

ssh_tunnel --status 3306
ssh_tunnel --stop 3306
```

Then connect with whatever client fits the resource:

```sh
mycli -h 127.0.0.1 -P 3306 -u <db_user> -p <db_pass> <db_name>
redis-cli -h 127.0.0.1 -p 6379
psql -h 127.0.0.1 -p 5432 -U <db_user> <db_name>
```

Re-running `ssh_tunnel` for the same local port closes any tunnel it
previously opened there first, so it's safe to re-run when switching
targets. `--stop` and `--status` never touch tunnels opened by anything
other than this script.
