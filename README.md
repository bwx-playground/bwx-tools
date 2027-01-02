# bwx-tools

Small command-line tools that I use every day. Each one works on its own.

| Tool | What it does |
| - | - |
| [aws-profile-switcher](aws-profile-switcher/README.md) | Switches `AWS_PROFILE` in the current terminal by name |
| [hosts-editor](hosts-editor/README.md) | Lists, adds, updates and deletes names in `/etc/hosts`, with a question first and an undo |
| [ssh-tunnel-resources](ssh-tunnel-resources/README.md) | Opens an SSH tunnel in the background to a database or other service behind a jump host |

## Use one

**For daily use: clone.** The code changes only when you pull. Then follow **Setup** in the README of the tool.

```sh
git clone https://github.com/bwx-playground/bwx-tools.git
```

**Without cloning: install.** This downloads the tool to `~/.local/share/bwx-tools` and adds one alias to your `~/.zshrc`. It
shows both and asks first. Run it again to update.

All its aliases stay together below the header `##--------------------------//bwx-tools`. It changes only lines that end with
`# bwx-tools: <tool>`, never your own, and keeps the earlier file as `~/.local/share/bwx-tools/zshrc.previous`.

```sh
bash <(curl -fsSL https://raw.githubusercontent.com/bwx-playground/bwx-tools/main/install.sh) hosts-editor
```

Without a tool name it lists all tools. `--remove hosts-editor` takes the tool and its alias away again.

**Only try it once.** This installs nothing:

```sh
bash <(curl -fsSL https://raw.githubusercontent.com/bwx-playground/bwx-tools/main/hosts-editor/hosts.sh) list
```

`aws-profile-switcher` changes your terminal, so it needs `source <(curl ...)` in place of `bash <(curl ...)`.

### Before you run a script from the internet

- Open the link in a browser and read the script first. It runs with your rights, and `hosts-editor` can ask for your
  password.
- `main` can change at any time. To get exactly the version that you read, put a commit ID in place of `main` in the link.
  For `install.sh`, also put `BWX_TOOLS_REF=<commit ID>` in front of `bash`.
- Do not use `curl ... | bash`: the script could then not read your answer to its question.

## Develop

`make check` runs the tests and needs Python 3 and `shellcheck`. AI coding agents read [AGENTS.md](AGENTS.md).

## License

[MIT](LICENSE)
