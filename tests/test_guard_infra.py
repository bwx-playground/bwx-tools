"""Behaviour of the Claude Code guard hook, run the way Claude Code runs it."""

import json
import subprocess
import sys
import unittest
from pathlib import Path

HOOK = Path(__file__).parent.parent / ".claude/hooks/guard_infra.py"

DENIED = [
    "kubectl delete pod web-0",
    "kubectl delete --help",  # The README uses this as a harmless live test.
    "kubectl -n prod delete deploy web",
    "kubectl --namespace=prod delete deploy web",
    "/usr/local/bin/kubectl delete ns prod",
    "sudo k3s kubectl delete node pi",
    "kubectl get pods && kubectl delete pod web-0",
    "kubectl get pods\nkubectl delete pod web-0",
    "kubectl \\\n  delete pod web-0",
    "kubectl get pods -o name | xargs kubectl delete",
    "bash -c 'kubectl delete pod web-0'",
    "ssh pi 'sudo k3s kubectl delete pod web-0'",
    'echo "$(kubectl delete pod web-0)"',
    "kubectl drain pi --ignore-daemonsets",
    "kubectl replace --force -f web.yaml",
    "kubectl get secrets",
    "kubectl get secret db -o yaml",
    "kubectl get secret/db -o yaml",
    "kubectl get -n prod pods,secrets",
    "kubectl describe secrets.v1. db",
    "kubectl config view --raw",
    "helm uninstall web",
    "terraform destroy",
    "terraform -chdir=infra destroy",
    "terraform apply -destroy",
    "terraform apply -auto-approve",
    "tofu state rm aws_s3_bucket.logs",
    "/usr/local/bin/k3s-uninstall.sh",
    "terraform state pull",
    "terragrunt destroy",
    "terragrunt run --all destroy",
    "pulumi destroy --yes",
    "pulumi up --yes",
    "pulumi config --show-secrets",
    "aws ec2 terminate-instances --instance-ids i-1",
    "aws --region eu-west-1 rds delete-db-instance --db-instance-identifier db",
    "aws s3 rb s3://bucket --force",
    "aws secretsmanager get-secret-value --secret-id db",
    "aws ssm get-parameter --name db --with-decryption",
    "aws ec2 describe-instances --output text | xargs aws ec2 terminate-instances",
    "for id in a b; do aws ec2 delete-volume --volume-id $id; done",
    "gcloud projects delete shop",
    "gcloud --project shop compute instances delete web",
    "gcloud secrets versions access latest --secret db",
    "az group delete -n shop",
    "az keyvault secret show --vault-name v -n db",
    "az storage account keys list -n shop",
    "argocd app delete web",
    "argocd account generate-token",
    "flux delete kustomization apps",
    "vault kv get secret/db",
    "vault kv metadata delete secret/db",
    "sops -d secrets.yaml",
    "ansible-vault view group_vars/all/vault.yml",
    "docker volume rm data",
    "docker system prune -af --volumes",
    "docker compose -f dev.yaml down -v",
    "docker run bitnami/kubectl delete pod web-0",
    "sudo -u ops docker volume prune",
    "docker-compose -f dev.yaml down -v",
    "helmfile -e prod destroy",
    "terragrunt --working-dir infra destroy",
    "gcloud storage rm -r gs://bucket",
    "az storage blob delete-batch -s container",
    "tofu-k3s plan",
    "tofu-k3s apply",
    "tofu-k3s",
    "cd argocd-apps && tofu-k3s destroy",
    "zsh -ic 'tofu-k3s plan'",
    "zsh -ic tofu-k3s",
    "k3s-iac-tokens",
    "echo x | k3s-iac-tokens",
    "security find-generic-password -a k3s-iac -s TF_VAR_argocd_auth_token -w",
    "/usr/bin/security find-internet-password -s github.com -g",
    'x="$(security find-generic-password -s y -w)"',
    "security -i",
    "security dump-keychain -d",
    "security export -k login.keychain -t all",
    "security delete-generic-password -a k3s-iac",
]

ASKED = [
    "kubectl apply -f web.yaml",
    "kubectl scale deploy web --replicas=0",
    "kubectl exec -it web-0 -- sh",
    "kubectl rollout restart deploy web",
    "kubectl some-new-verb",
    "kubectl get --raw /api/v1/secrets",
    "kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml get pods",
    "kubectl --context=prod get pods",
    "KUBECONFIG=~/.kube/config kubectl get pods",
    "export KUBECONFIG=~/.kube/config",
    "kubectl apply --dry-run=none -f web.yaml",
    "helm upgrade --install web ./chart",
    "helm get values web",
    "terraform apply",
    "terraform output",
    "kubectl get pods 'unterminated",
    "terragrunt run-all apply",
    "pulumi up",
    "aws ec2 stop-instances --instance-ids i-1",
    "aws s3 sync ./site s3://bucket --delete",
    "aws --profile prod ec2 describe-instances",
    "AWS_PROFILE=prod aws ec2 describe-instances",
    "gcloud compute ssh web",
    "az vm restart -n web -g shop",
    "argocd app sync web",
    "flux reconcile kustomization apps",
    "vault kv put secret/db user=app",
    "ansible-playbook site.yml",
    "docker push example.com/web:1.0.0",
    "docker system prune",
    "vault kv get 'unterminated",
    "security unlock-keychain",
    "security add-generic-password -a me -s test -w x",
]

PASSED = [
    "ls -la",
    "make check",
    "kubectl get pods -A",
    "kubectl -n kube-system describe pod coredns",
    "kubectl logs web-0 --tail=100 | grep -i error",
    "kubectl diff -f web.yaml",
    "kubectl apply --dry-run=server -f web.yaml",
    "kubectl auth can-i delete pods",
    "kubectl rollout status deploy web",
    "helm template ./chart",
    "terraform plan -out=tfplan",
    "terraform fmt -check",
    "git commit -m 'explain why kubectl delete is blocked'",
    "grep -r 'terraform destroy' docs",
    "echo it's fine",
    "terragrunt run --all plan",
    "pulumi preview",
    "aws sts get-caller-identity",
    "aws --region eu-west-1 ec2 describe-instances --filters Name=tag:env,Values=dev",
    "aws s3 ls",
    "gcloud compute instances list --project shop",
    "az vm list -g shop",
    "argocd app diff web",
    "flux get kustomizations -A",
    "vault status",
    "ansible-playbook site.yml --check --diff",
    "docker build -t web .",
    "docker compose down",
    "docker-compose down",
    "helmfile -e prod diff",
    "aws --version",
    "ls manifests/vault manifests/argocd",
    "cd vault",
    "cat docker/README.md",
    "whence -w tofu-k3s",
    "grep -n tofu-k3s README.md",
    "security find-identity -v",
    "ls docs/security",
    "cd security",
]

# Real bypasses, kept as tests so nobody mistakes the hook for a boundary.
KNOWN_GAPS = [
    "k=kubectl; $k delete pod web-0",
    "python3 -c 'import os; os.system(\"kubectl delete pod web-0\")'",
    "curl -k -X DELETE https://pi:6443/api/v1/namespaces/default/pods/web-0",
    "make destroy",
    "c=tofu-k3s; $c plan",
]


def run_hook(stdin):
    return subprocess.run(
        [sys.executable, str(HOOK)], input=stdin, capture_output=True, text=True
    )


def decide(command):
    result = run_hook(json.dumps({"tool_name": "Bash", "tool_input": {"command": command}}))
    if result.returncode != 0:
        raise AssertionError(result.stderr)
    if not result.stdout:
        return None
    return json.loads(result.stdout)["hookSpecificOutput"]["permissionDecision"]


class GuardInfraTest(unittest.TestCase):
    def assert_all(self, commands, expected):
        for command in commands:
            with self.subTest(command=command):
                self.assertEqual(decide(command), expected)

    def test_denies_destructive_commands_and_secret_reads(self):
        self.assert_all(DENIED, "deny")

    def test_asks_before_anything_not_known_to_be_read_only(self):
        self.assert_all(ASKED, "ask")

    def test_stays_out_of_read_only_and_unrelated_commands(self):
        self.assert_all(PASSED, None)

    def test_known_gaps_are_not_caught(self):
        self.assert_all(KNOWN_GAPS, None)

    def test_malformed_event_fails_so_that_claude_code_blocks_the_call(self):
        self.assertNotEqual(run_hook("not json").returncode, 0)


if __name__ == "__main__":
    unittest.main()
