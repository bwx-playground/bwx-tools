#!/usr/bin/env python3
"""Claude Code PreToolUse hook: stop risky infrastructure commands.

Reads the hook event as JSON on stdin. Prints a "deny" or "ask" decision, or
nothing, which leaves the command to the normal permission flow.

Commands that destroy things or reveal secrets are denied. Known read-only
commands pass. Every other command of a tool listed here asks a person, so a
subcommand this file has never heard of is not silently allowed. Docker is the
exception: only its risky commands are listed. To cover another tool, add a row
to CLIS and its cases to tests/test_guard_infra.py.

This catches mistakes. It is not a security boundary: a shell offers endless
ways to hide a command (see KNOWN_GAPS in tests/test_guard_infra.py). The
boundary is that this repository has no credentials.
"""

import json
import re
import shlex
import sys
from typing import NamedTuple

DENY, ASK = "deny", "ask"

TOOLS = {"kubectl", "helm", "terraform", "tofu", "terragrunt"}
# These use real tokens (see the k3s-iac README), so only a person runs them.
TOKEN_COMMANDS = {"tofu-k3s", "k3s-iac-tokens"}
SHELLS = {"sh", "bash", "zsh", "dash", "eval", "ssh"}
# Words that can come before the real command.
WRAPPERS = SHELLS | {
    "sudo", "env", "xargs", "time", "timeout", "nohup", "exec", "command", "watch",
    "if", "then", "else", "do", "while", "until", "!", "{",
}
# These print or search text, so a tool name in their arguments is not a command.
TEXT_ONLY = {"echo", "printf", "grep", "rg", "git", "gh", "man", "which", "type"}
SEPARATORS = set(";&|()<>\n")
ASSIGNMENT = re.compile(r"^[A-Za-z_]\w*=")

KUBECTL_READS = {
    "api-resources", "api-versions", "cluster-info", "describe", "diff", "events",
    "explain", "get", "logs", "top", "version", "wait", "help",
}
HELM_READS = {
    "env", "history", "lint", "list", "ls", "search", "show", "status", "template",
    "version", "help",
}
TERRAFORM_READS = {"fmt", "graph", "init", "plan", "providers", "validate", "version"}

# Global flags that take a separate value, so the value is not read as the verb.
VALUE_FLAGS = {
    "-n", "--namespace", "--context", "--cluster", "--user", "--kubeconfig", "-s",
    "--server", "--token", "--as", "--as-group", "--request-timeout", "--kube-context",
    "-o", "--output", "-l", "--selector", "-c", "--container", "-f", "--filename",
    "--region", "--profile", "--project", "--working-dir", "--environment",
}
IDENTITY_FLAGS = {
    "--kubeconfig", "--context", "--kube-context", "--cluster", "--user", "--token",
    "--as", "--as-group", "--server", "-s",
}
CLOUD_IDENTITY_FLAGS = {"--profile", "--account", "--impersonate-service-account"}
IDENTITY_VARIABLES = ("KUBECONFIG=", "AWS_PROFILE=")


class Cli(NamedTuple):
    """Patterns for one tool, matched against its subcommands, then its flags."""

    destroys: str
    reveals: str
    reads: str


NEVER = r"(?!)"
CLIS = {
    "aws": Cli(
        destroys=r"\S+ (delete|terminate|purge)-\S+|s3 (rb|rm)",
        reveals=r"secretsmanager (batch-)?get-secret-value|ssm get-param.* --with-decryption"
        r"|ecr get-login-password|eks get-token|sts (get-session-token|assume-role\S*)"
        r"|configure (get|export-credentials)|ec2 get-password-data",
        reads=r"\S+ (describe|list|get|head|lookup|filter|search|batch-get)-\S+|s3 ls"
        r"|logs tail|\S+ wait|(\S+ )*help|--version",
    ),
    "gcloud": Cli(
        destroys=r"(\S+ )*delete|storage rm",
        reveals=r"secrets versions access|auth (application-default )?print-\S+-token",
        reads=r"([a-z-]+ )+(list|describe|read|get-iam-policy)|info|version|help",
    ),
    "az": Cli(
        destroys=r"(\S+ )*(delete|delete-batch|purge)",
        reveals=r"keyvault secret (show|download)|account get-access-token"
        r"|(\S+ )*(keys? list|list-keys|show-connection-string)|aks get-credentials",
        reads=r"([a-z-]+ )+(list|show)|version|help",
    ),
    "pulumi": Cli(
        destroys=r"destroy|stack rm|state delete|(up|update) (.* )?(--yes|-y|--skip-preview)",
        reveals=r"(.* )?--show-secrets|env open",
        reads=r"preview|stack ls|about|whoami|logs|version|help",
    ),
    "argocd": Cli(
        destroys=r"(\S+ )*(delete|delete-resource|rm)",
        reveals=r"account generate-token|admin initial-password",
        reads=r"app (get|list|diff|history|logs|manifests|resources|wait)"
        r"|(account|appset|cluster|proj|repo) (get|list)|version|help",
    ),
    "flux": Cli(
        destroys=r"delete|uninstall",
        reveals=NEVER,
        reads=r"get|logs|events|check|diff|tree|trace|stats|version|help",
    ),
    "vault": Cli(
        destroys=r"delete|kv (metadata )?(delete|destroy)|(auth|secrets) disable"
        r"|(lease|token) revoke|operator seal",
        reveals=r"read|kv get|print token|token create|unwrap"
        r"|operator (init|unseal|generate-root|rekey)",
        reads=r"status|(kv )?list|(audit|auth|policy|secrets) list|policy read|version|help",
    ),
    "sops": Cli(
        destroys=NEVER,
        reveals=r"(.* )?(-d|--decrypt|decrypt|edit|exec-env|exec-file)",
        reads=r"(.* )?--version|filestatus",
    ),
    "ansible-playbook": Cli(
        destroys=NEVER,
        reveals=NEVER,
        reads=r"(.* )?(--check|-C|--syntax-check|--list-\S+|--version|--help)",
    ),
    "security": Cli(  # the macOS Keychain
        destroys=r"delete-\S+",
        reveals=r"find-(generic|internet)-password|dump-keychain|export|-[ip]",
        reads=r"find-(certificate|identity)|list-keychains|show-keychain-info|verify-cert|help",
    ),
    "ansible-vault": Cli(destroys=NEVER, reveals=r"view|decrypt|edit", reads=r"--help"),
    "helmfile": Cli(
        destroys=r"(\S+ )*(destroy|delete)",
        reveals=NEVER,
        reads=r"(\S+ )*(diff|lint|list|status|template|version)|--version|help",
    ),
    "docker-compose": Cli(
        destroys=r"(\S+ )*down (.* )?(-v|--volumes)", reveals=NEVER, reads=r".*"
    ),
    "docker": Cli(
        destroys=r"volume (rm|remove|prune)|system prune (.* )?--volumes"
        r"|compose (\S+ )*down (.* )?(-v|--volumes)",
        reveals=NEVER,
        reads=r"(?!(rm|rmi|push|(image|container|network) rm|(\S+ )?prune)( |$)).*",
    ),
}
CLIS["podman"] = CLIS["docker"]
MENTIONS_TOOL = re.compile(rf"\b({'|'.join([*TOOLS, *CLIS, *TOKEN_COMMANDS, 'k3s'])})\b")


def split_commands(command):
    """Split a shell line into simple commands, each a list of words."""
    command = command.replace("\\\n", " ")
    lexer = shlex.shlex(command, posix=True, punctuation_chars=";&|()<>\n")
    lexer.whitespace = " \t\r"
    lexer.whitespace_split = True
    lexer.commenters = ""
    commands, words = [], []
    for token in lexer:
        if token and set(token) <= SEPARATORS:
            commands.append(words)
            words = []
        else:
            words.append(token)
    commands.append(words)
    return [words for words in commands if words]


def positionals(args):
    """Return the arguments that are neither flags nor the values of known flags."""
    result, skip = [], False
    for arg in args:
        if skip:
            skip = False
        elif arg.startswith("-"):
            skip = arg in VALUE_FLAGS
        else:
            result.append(arg)
    return result


def has_flag(args, *names):
    return any(arg.split("=", 1)[0] in names for arg in args)


def is_secret(word):
    """True for secret, secrets, secret/name, secrets.v1 and pods,secrets."""
    kinds = (re.split(r"[/.]", part, maxsplit=1)[0] for part in word.lower().split(","))
    return any(kind in {"secret", "secrets"} for kind in kinds)


def check_kubectl(args):
    words = positionals(args)
    verb = words[0] if words else "help"
    if verb in {"delete", "drain"}:
        return DENY, f"kubectl {verb} removes running resources"
    if verb == "replace" and has_flag(args, "--force"):
        return DENY, "kubectl replace --force deletes the object first"
    if verb in {"get", "describe"} and any(is_secret(word) for word in words[1:]):
        return DENY, "this reads Kubernetes Secrets"
    if verb == "config" and has_flag(args, "--raw"):
        return DENY, "this prints cluster credentials"
    if has_flag(args, *IDENTITY_FLAGS):
        return ASK, "this selects a different cluster or identity"
    if verb == "get" and has_flag(args, "--raw"):
        return ASK, "kubectl get --raw can read any API path"
    if verb == "apply" and any(
        arg in {"--dry-run=client", "--dry-run=server"} for arg in args
    ):
        return None
    if verb in KUBECTL_READS or words[:2] in (["auth", "can-i"], ["rollout", "status"]):
        return None
    return ASK, f"kubectl {verb} is not on the read-only list"


def check_helm(args):
    words = positionals(args)
    verb = words[0] if words else "help"
    if verb in {"uninstall", "delete", "un", "del"}:
        return DENY, f"helm {verb} removes a release"
    if has_flag(args, *IDENTITY_FLAGS):
        return ASK, "this selects a different cluster or identity"
    if verb in HELM_READS:
        return None
    return ASK, f"helm {verb} is not on the read-only list"


def check_terraform(args):
    words = positionals(args)
    if words and words[0] in {"run", "run-all"}:  # terragrunt
        words = words[1:]
    verb = words[0] if words else "help"
    if verb == "destroy" or has_flag(args, "-destroy", "--destroy") and verb == "apply":
        return DENY, "this destroys infrastructure"
    if verb == "apply" and has_flag(args, "-auto-approve", "--auto-approve"):
        return DENY, "this applies without a reviewed plan"
    if words[:2] == ["state", "rm"]:
        return DENY, "this removes resources from Terraform state"
    if words[:2] == ["state", "pull"]:
        return DENY, "this prints Terraform state, which can hold secrets"
    if verb in TERRAFORM_READS or verb == "help" or words[:2] == ["state", "list"]:
        return None
    return ASK, f"terraform {verb} is not on the read-only list"


def check_cli(name, args):
    cli = CLIS[name]
    line = " ".join(positionals(args) + [arg for arg in args if arg.startswith("-")])

    def matches(pattern):
        return re.match(rf"({pattern})( |$)", line, flags=re.DOTALL)

    if matches(cli.destroys):
        return DENY, f"this {name} command removes something"
    if matches(cli.reveals):
        return DENY, f"this {name} command prints or issues a secret"
    if has_flag(args, *CLOUD_IDENTITY_FLAGS):
        return ASK, "this selects a different account or identity"
    if not args or matches(cli.reads):
        return None
    return ASK, f"this {name} command is not on the read-only list"


def check_words(words):
    """Yield a finding, or None, for each tool call inside one simple command."""
    # $(...) and `...` run even inside double quotes.
    for word in words:
        for inner in re.findall(r"\$\((.*)\)|`([^`]*)`", word, flags=re.DOTALL):
            yield check_command("".join(inner))

    names = [word.rsplit("/", 1)[-1] for word in words]
    start = next((i for i, w in enumerate(words) if not ASSIGNMENT.match(w)), 0)
    first = names[start]
    if first in TEXT_ONLY:
        return
    if any(word.startswith(IDENTITY_VARIABLES) for word in words):
        yield ASK, "this selects a different cluster, account or identity"

    for index, name in enumerate(names):
        rest = words[index + 1 :]
        if name in {"k3s-uninstall.sh", "k3s-agent-uninstall.sh", "k3s-killall.sh"}:
            yield DENY, f"{name} takes down the k3s node"
        elif name in SHELLS:
            for word in rest:
                if any(c.isspace() for c in word):
                    yield check_command(word)
        elif name in CLIS or name in TOKEN_COMMANDS:
            # Names such as "vault" are also folders, so check only where a command can be.
            before = words[index - 1] if index else ""
            if index == start or first in WRAPPERS or before in {"--", "-exec"}:
                if name in TOKEN_COMMANDS:
                    yield DENY, f"{name} uses the real tokens"
                else:
                    yield check_cli(name, rest)
        elif name in TOOLS:
            if name == "kubectl":
                yield check_kubectl(rest)
            elif name == "helm":
                yield check_helm(rest)
            else:
                yield check_terraform(rest)
            return


def check_command(command):
    """Return (decision, reason) for a shell command, or None to stay out of it."""
    try:
        commands = split_commands(command)
    except ValueError:
        if MENTIONS_TOOL.search(command):
            return ASK, "the guard could not parse this command"
        return None
    findings = [f for words in commands for f in check_words(words) if f]
    return next((f for f in findings if f[0] == DENY), findings[0] if findings else None)


def main():
    event = json.load(sys.stdin)
    finding = check_command(event["tool_input"]["command"])
    if finding is None:
        return
    decision, reason = finding
    if decision == DENY:
        reason += ". Give the person the exact command to run instead."
    output = {
        "hookEventName": "PreToolUse",
        "permissionDecision": decision,
        "permissionDecisionReason": f"guard_infra: {reason}",
    }
    print(json.dumps({"hookSpecificOutput": output}))


if __name__ == "__main__":
    main()
