# hosts-editor

List, add, update and delete names in `/etc/hosts`, without opening the file in
an editor. Works with the bash that macOS has, and needs nothing else.

## Setup

Add to `~/.zshrc`, then open a new terminal:

```sh
alias hosts='~/path/to/bwx-tools/hosts-editor/hosts.sh'
```

## Usage

```sh
hosts list                                  # your names, without those of the system
hosts add 192.0.2.10 app.example            # add one name, or more: add <ip> <name> <name>
hosts update app.example 192.0.2.20         # change the address of a name
hosts delete app.example                    # delete one name, or more
hosts undo                                  # go back to before the last change
```

Example:

```
$ hosts update app.example 192.0.2.20
-192.0.2.10  app.example
+192.0.2.20  app.example
Write this to /etc/hosts? [y/N] y
Password:
Done. To go back: hosts undo
```

Put `-y` first to skip the question: `hosts -y delete app.example`.

## Good to know

- It asks for your password only to write, because `/etc/hosts` belongs to root.
  Do not run the script itself with `sudo`.
- `localhost` and `broadcasthost` are never changed. Comments and all other lines
  stay exactly as they are.
- `add` refuses a name that already has another address. Use `update` for that.
- An IPv4 and an IPv6 address of the same name are separate. `update` changes only
  the kind you give, and `delete` removes both.
- The hosts file has no wildcards, so add each name.
- The earlier version is in `~/.local/state/hosts-editor/previous`. Only the last one
  is kept.
- On macOS it also clears the DNS cache. A browser can still remember an old address
  until you restart it.

## Test

```sh
./hosts-editor/test.sh    # uses a temporary file, never /etc/hosts
```
