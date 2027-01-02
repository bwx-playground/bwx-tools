---
name: review-tool-change
description: Review a change to a command-line tool in this repository for safety, private data and compatibility. Use when a script is added or changed, before a pull request is merged, or when asked whether a tool is safe to run.
---

# Review a tool change

1. Find what changed with `git diff`. Read the whole script, not only the changed lines.
2. Run `make check`.
3. Work through the checks below. Report only real problems in this change, not the whole list.
4. Do not run the tool against real settings. If only a real run can settle a question, give the person the command.

## Checks

- **Private data:** no real address, host name, account ID, user name, key or local path, also not in examples, tests and
  commit messages. The repository is public, and Git keeps what was pushed.
- **Damage:** what is lost if it stops halfway, runs twice, or gets a wrong argument? It asks before it changes or
  deletes something, and there is a way back.
- **Input:** every argument is checked and quoted. A name with a space, `*` or `;` does no harm.
- **Rights:** `sudo` covers only the one command that needs it. Files that hold private data are not readable by others.
- **Compatibility:** it works with the bash 3.2 and the BSD tools of macOS, such as `sed`, `awk` and `date`.
- **Sourced scripts:** they use `return`, work in zsh, and leave no helper names behind.
- **Help:** the README, the help text and the script say the same.

## Output

One line first: safe to merge, safe after fixes, or not safe. Then a table with severity, `file:line`, what would go
wrong, and the fix. End with what you could not verify.
