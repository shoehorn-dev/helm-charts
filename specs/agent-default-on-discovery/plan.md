# Plan: default-on connected and Helm discovery (shoehorn-k8s-agent chart)

Goal: every agent discovery feature is on unless the customer turns it off.
`manifestMirror` and `nodeInfo` are already on. This turns on `connected` and
`helm`. ArgoCD/Flux stay opt-in (user decision 2026-11-30, see status.md).

Research: `research-2026-11-30-default-on-discovery.md`.

## Task 1: config checksum from a single source (pre-existing bug R4)

The pod restarts on a config change only when `checksum/config` changes. Make
`configmap.yaml` render its data from `shoehorn-agent.configmap`, so the
checksum covers every key by construction.

- [x] Write `.github/scripts/check_agent_config_checksum.sh`: for each value
      that changes the ConfigMap, render the Deployment with and without it and
      require a different `checksum/config`.
- [x] Run it, see it fail (connected, region, fullSyncMaxWait, ...).
- [x] Move the ConfigMap data into the helper; `configmap.yaml` includes it.
- [x] Run it, see it pass. Existing unit tests stay green (ConfigMap output
      unchanged).
- [x] Wire the script into `.github/workflows/ci.yaml`.

## Task 2: connected and helm on by default, explicit opt-out

- [x] Write `tests/discovery_defaults_test.yaml`:
      - ConfigMap: `SHOEHORN_CONNECTED_ENABLED: "true"` and
        `SHOEHORN_HELM_ENABLED: "true"` (+ namespace `""`, interval `5m`) by default.
      - Opt-out renders explicit `"false"`; Helm namespace/interval keys absent.
      - ClusterRole: Secret `list` and connected rules present by default;
        both absent when both are off; Secret rule kept when only one is off.
      - Scoped mode: per-namespace Role has the Secret rule by default; the
        scoped ClusterRole has clusterroles/clusterrolebindings by default.
- [x] Run, see the default-on cases fail.
- [x] `values.yaml`: `connected.enabled: true`, `helm.enabled: true`, comments
      rewritten for opt-out.
- [x] Helper: always render `SHOEHORN_CONNECTED_ENABLED` / `SHOEHORN_HELM_ENABLED`.
- [x] Run, see them pass.

## Task 3: docs, schema, release metadata

- [x] README: "Optional discovery" section becomes default-on with opt-out
      instructions and the security note; fix scoped-RBAC line (Secret rule
      applies to helm OR connected).
- [x] `values.schema.json`: check for defaults/descriptions of these keys.
- [x] Examples: values-scoped.yaml gets a commented opt-out; the others stay on the defaults.
- [x] `Chart.yaml`: version `0.7.2`, replace `artifacthub.io/changes`
      (0.7.1 is released) with: changed (default-on, upgrade grants Secret
      list; how to opt out), fixed (checksum restarts).

## Task 4: validate

- [x] `helm lint` + `helm template` as CI does, `helm unittest shoehorn-k8s-agent/`.
- [x] Every example renders.
- [x] `release_tool.py metadata/check shoehorn-k8s-agent` and its unit tests.
- [x] Checksum script passes.
- [ ] Review panel on a different model, uncertainty check.
