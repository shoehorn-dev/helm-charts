#!/usr/bin/env bash
# The agent reads its ConfigMap as env vars at startup, so it only picks up a
# config change when the pod restarts, and the pod only restarts when the
# Deployment's checksum/config annotation changes. This checks that the
# annotation is the sha256 of exactly the rendered ConfigMap data, so every
# key, present or future, restarts the agent when it changes.
#
# helm-unittest can't hash one template's output and compare it with another's,
# so this runs as a script. Usage: check_agent_config_checksum.sh [chart-dir]
set -euo pipefail

CHART="${1:-shoehorn-k8s-agent}"
BASE=(
  --set shoehorn.apiURL=https://test.example.com
  --set shoehorn.apiToken=ci-test
  --set shoehorn.cluster.id=ci-test
)

# Every value that makes a conditional ConfigMap key render, so the data
# hashed below holds all of them at once.
ALL_OPTIONS=(
  --set shoehorn.cluster.provider=aks
  --set shoehorn.cluster.region=westeurope
  --set shoehorn.cluster.environment=production
  --set-string agent.eventChannelSize=5000
  --set-string agent.batchChannelSize=500
  --set agent.resyncPeriod=30m
  --set-string agent.rateLimit=200
  --set-string agent.rateBurst=400
  --set agent.fullSyncMaxWait=1h
  --set-string agent.kubernetes.apiQPS=80
  --set-string agent.kubernetes.apiBurst=160
  --set 'agent.kubernetes.namespaces={team-a,team-b}'
  --set 'agent.kubernetes.excludeNamespaces={kube-system}'
  --set agent.kubernetes.labelSelector=app=x
  --set 'agent.kubernetes.watchedKinds={Deployment}'
  --set agent.kubernetes.scopeMode=namespaces
  --set agent.gitops.argocd.enabled=true
  --set agent.gitops.argocd.serverURL=https://argocd.example.com
  --set agent.helm.namespace=team-a
)

failed=0

# check LABEL [helm args...]: checksum/config must equal the hash of the data.
check() {
  local label="$1"; shift
  local cm deploy want got
  if ! cm=$(helm template ci-test "$CHART" "${BASE[@]}" "$@" --show-only templates/configmap.yaml); then
    echo "FAIL $label: the ConfigMap did not render" >&2; failed=1; return
  fi
  if ! deploy=$(helm template ci-test "$CHART" "${BASE[@]}" "$@" --show-only templates/deployment.yaml); then
    echo "FAIL $label: the Deployment did not render" >&2; failed=1; return
  fi
  want=$(awk '$1 == "checksum/config:" { print $2 }' <<<"$deploy")
  # The data block, unindented, without the final newline: the helper's output.
  got=$(awk 'd { print } /^data:/ { d = 1 }' <<<"$cm" | sed 's/^  //' | head -c -1 | sha256sum | cut -d' ' -f1)
  if [ -z "$want" ]; then
    echo "FAIL $label: the Deployment has no checksum/config annotation" >&2; failed=1
  elif [ "$want" != "$got" ]; then
    echo "FAIL $label: checksum/config is not the hash of the ConfigMap data, so a config change may not restart the agent" >&2
    failed=1
  else
    echo "ok: $label"
  fi
}

check "defaults"
check "every optional key" "${ALL_OPTIONS[@]}"
check "flux" --set agent.gitops.fluxcd.enabled=true
check "discovery off" --set agent.connected.enabled=false --set agent.helm.enabled=false
for example in "$CHART"/examples/*.yaml; do
  check "$(basename "$example")" -f "$example"
done

exit "$failed"
