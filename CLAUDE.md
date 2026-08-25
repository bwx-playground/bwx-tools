# CLAUDE.md

## Project
`bwx-tools` is a personal grab-bag of standalone CLI tools/scripts — things
like environment switchers, small automation helpers, etc. Public repo:
nothing sensitive (real credentials, account IDs, internal hostnames/IPs,
absolute local paths) ever gets committed, including in examples or docs.
When in doubt, genericize the example.

## Conventions
- One directory per tool, self-contained: `<tool-name>/`. Each tool
  directory owns its own `README.md` with usage and dependencies — this
  root CLAUDE.md only covers conventions that apply across every tool,
  never a single tool's specifics.
- No shared `lib/` or common runtime. Each tool picks whatever language
  fits it best (bash, Python, Go, ...) rather than reaching for a shared
  framework across a handful of unrelated one-off scripts. Revisit this
  only if real duplication shows up across 3+ tools — don't build it
  ahead of need.
- Shell scripts get a `#!/usr/bin/env bash` shebang (for direct
  execution/testing) and should be shellcheck-clean.
- Any script meant to mutate the *calling* shell's environment (profile
  switchers, env-var toggles, etc.) must be written to be **sourced**,
  not executed — a script run as `./foo.sh` only changes env vars in the
  subshell it runs in; the parent interactive shell never sees the
  change. Such scripts must:
  - detect sourced-vs-executed, which works differently under bash vs
    zsh (`$BASH_SOURCE` vs `$ZSH_EVAL_CONTEXT`) — see
    `aws-profile-switcher/aws-profile-switcher.sh` for the pattern
  - use `return` (never `exit`) on early termination when sourced —
    `exit` in a sourced script kills the user's entire terminal session,
    not just the script
  - avoid bash-only syntax (arrays, bash-specific `[[ ]]` semantics)
    whose behavior would change if the file is sourced under zsh instead
    of bash — a zsh alias (`alias x='source foo.sh'`) sources the file
    directly into the zsh process, so the `#!/usr/bin/env bash` shebang
    is never consulted on that path
- License: MIT, repo-wide (see `LICENSE`), not per-tool.

## Tools
- `aws-profile-switcher/` — sets `AWS_PROFILE` for the current shell by
  name, reading profiles from `~/.aws/config` / `~/.aws/credentials`.
  Meant to be sourced via a shell alias (`awp`) — see its own README.
- `ssh-tunnel-resources/` — opens a persistent SSH local-port-forward
  tunnel to any TCP resource behind a bastion/jump host (DB, Redis,
  internal API, ...), backgrounded via SSH `ControlMaster`. State lives
  in the background ssh process + its control socket on disk, not shell
  vars, so unlike `aws-profile-switcher` it only needs sourcing once (to
  define the function), not on every invocation — see its own README.

## Working style
- Investigate current state (read files, run read-only commands) before
  proposing changes.
- State assumptions explicitly instead of asking, unless truly blocked.
- Show a plan/diff before applying anything destructive.
- Verify shell scripts with `bash -n` (syntax) and `shellcheck` (if
  available) before declaring done.
- Never commit real secrets, account IDs, or personal absolute paths —
  this repo is public.
