#!/usr/bin/env bash
# coding=utf-8

set -euo pipefail

# kube-linter is installed from the Go module proxy (proxy.golang.org)
# instead of being looked up through api.github.com: unauthenticated API
# calls from GitHub-hosted runners share the per-IP rate limit across the
# whole Actions fleet, which made CI fail with "Github rate-limiter failed
# the request. Either authenticate or wait a couple of minutes."
# Note: the module path is golang.stackrox.io/kube-linter, NOT
# github.com/stackrox/kube-linter.
KUBE_LINTER_VERSION=v0.8.3
KUBE_LINTER="$(pwd)/bin/kube-linter"

# Skip installing if the binary is present already, e.g. when the script is
# used multiple times or when CI restored bin/ from a cache.
if [ ! -x "${KUBE_LINTER}" ]; then
  mkdir -p "$(dirname "${KUBE_LINTER}")"
  GOBIN="$(dirname "${KUBE_LINTER}")" go install "golang.stackrox.io/kube-linter/cmd/kube-linter@${KUBE_LINTER_VERSION}"
fi

mkdir -p lint
kubectl get ${TEST:-pulp,pulpbackup,pulprestore},pvc,configmap,serviceaccount,secret,networkpolicy,ingress,service,deployment,statefulset,hpa,job,cronjob -o yaml > ./lint/k8s-all.yaml
"${KUBE_LINTER}" lint ./lint --config .ci/assets/kubernetes/.kube-linter.yaml
