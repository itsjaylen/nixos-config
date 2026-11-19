#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ $EUID -ne 0 ]]; then
  echo "Run with sudo: sudo $0" >&2
  exit 1
fi

extract() {
  sudo -u jaylen -H sops -d --extract "[\"slopuploader\"][\"$1\"]" secrets/server/apps.yaml
}

echo "==> Updating slopuploader-secrets"
kubectl create secret generic slopuploader-secrets \
  --from-file=admin-token=<(extract admin_token | tr -d '\n') \
  --from-file=s3-access-key=<(extract s3_access_key | tr -d '\n') \
  --from-file=s3-secret-key=<(extract s3_secret_key | tr -d '\n') \
  --from-file=db-password=<(extract db_password | tr -d '\n') \
  --dry-run=client -o yaml | kubectl apply -f -

echo "==> Restarting deployment"
kubectl rollout restart deployment/slopuploader
kubectl rollout status deployment/slopuploader --timeout=60s

echo "==> Done"