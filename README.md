# bwx-tools

Small command-line tools that I use every day. Each one works on its own.

| Tool | What it does |
| - | - |
| [aws-profile-switcher](aws-profile-switcher/README.md) | Switches `AWS_PROFILE` in the current terminal by name |
| [hosts-editor](hosts-editor/README.md) | Lists, adds, updates and deletes names in `/etc/hosts`, with a question first and an undo |
| [ssh-tunnel-resources](ssh-tunnel-resources/README.md) | Opens an SSH tunnel in the background to a database or other service behind a jump host |

## Use one

```sh
git clone https://github.com/bwx-playground/bwx-tools.git
```

Then follow **Setup** in the README of the tool. It adds one line to your `~/.zshrc`.

## Develop

`make check` runs the tests and needs Python 3 and `shellcheck`. AI coding agents read [AGENTS.md](AGENTS.md).

## License

[MIT](LICENSE)
