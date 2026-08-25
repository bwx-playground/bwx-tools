# aws-profile-switcher

Switch `AWS_PROFILE` for your current shell by name, reading whatever
profiles are already in `~/.aws/config` / `~/.aws/credentials`. No `aws`
CLI dependency — it just parses those two files and exports a variable.

## Why sourced, not executed

A script run as `./aws-profile-switcher.sh` only changes environment
variables inside the subshell it runs in — that subshell exits the moment
the script finishes, taking the change with it. Your interactive shell
never sees `AWS_PROFILE` change. So this script must be **sourced**, and
the `awp` alias below does that for you automatically.

## Setup

Add to `~/.zshrc` (note the `source`, not just the path):

```sh
alias awp='source ~/path/to/bwx-tools/aws-profile-switcher/aws-profile-switcher.sh'
```

Reload your shell (`source ~/.zshrc` or open a new terminal).

## Usage

```sh
awp list          # list profiles found in ~/.aws/config and ~/.aws/credentials
                   # (current one is marked with *)
awp <profile>      # export AWS_PROFILE=<profile> for this shell
awp                # show usage + the currently active profile
```

Example:

```
$ awp list
* default
  dev
  prod

$ awp prod
AWS_PROFILE set to 'prod'
```

Switching to a name that isn't a known profile fails with a list of the
valid ones instead of silently exporting a bogus value.
