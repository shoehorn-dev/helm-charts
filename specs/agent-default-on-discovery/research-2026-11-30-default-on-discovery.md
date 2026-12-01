# Research: default-on connected and Helm discovery in shoehorn-k8s-agent

Date: 2026-11-30

## Claims

| # | Claim | Status | Source |
|---|---|---|---|
| R1 | `list` and `watch` on Secrets reveal Secret contents, not only names. | Verified | Kubernetes docs, [RBAC good practices](https://kubernetes.io/docs/concepts/security/rbac-good-practices/): "list and watch access also effectively allow users to reveal the Secret contents". |
| R2 | The agent treats an unset `SHOEHORN_CONNECTED_ENABLED` / `SHOEHORN_HELM_ENABLED` as off. | Verified | `shoehorn-k8s-agents/internal/config/config.go:282,287` (`p.boolEnv(..., false)`), agent at `b55535d`. |
| R3 | `connected` and `helm` need the same Secret rule (`list` on secrets); `connected` adds SA, bindings, roles, ConfigMaps, PVCs. Turning `helm` on next to `connected` adds no RBAC. | Verified | `templates/clusterrole.yaml:75-105`, `templates/scoped-role.yaml:78-100`, `templates/scoped-clusterrole.yaml:29-40`. |
| R4 | The pod's `checksum/config` is computed from `shoehorn-agent.configmap` in `_helpers.tpl`, a hand-kept copy of `configmap.yaml`. It is missing 13 keys, `SHOEHORN_CONNECTED_ENABLED` among them, so changing those values does not restart the agent, which reads its config from env at startup. | Verified | Key diff of `templates/configmap.yaml` against `_helpers.tpl:86-146`; helper introduced in `53506065`. Pre-existing. |
| R5 | Defaulting ArgoCD on would break installs on clusters without an `argocd` namespace (the namespaced gitops Role targets it). | Verified by reading `templates/gitops-role.yaml`. User decided 2026-11-30 to leave ArgoCD opt-in, so out of scope. |
| R6 | The agent tolerates an enabled GitOps tool whose CRDs are not installed (discovery gate, info log). | Verified | `shoehorn-k8s-agents/internal/gitops/discovery_gate.go:116,155-165`. Context only; ArgoCD stays opt-in. |

## Memory measurement (2026-12-01)

Setup: minikube (profile `chart-verify`), agent 0.6.000 image, this branch's
chart with `resources.limits.memory=2Gi` so nothing is OOMKilled. 5 namespaces
x 6 Helm releases x 10 revisions = 300 `helm.sh/release.v1` Secrets of ~874KB
(base64; incompressible 200KB payload), ~200MB of Secret data, plus one
Deployment per namespace. A stub API in the cluster answers every push with
200 so the agent reaches steady state (with an unreachable API the startup
full sync never completes and the numbers are meaningless: 13-14Mi).
Peak = cgroup `memory.peak` after 150s; current = `memory.current`.

| Config | Peak | After 150s |
|---|---|---|
| both off | 12Mi | 10Mi |
| connected only | 181Mi | 179Mi |
| helm only | 605Mi | 510Mi |
| both on (new defaults) | 702Mi | 197Mi |

Default limit is 150Mi. Verified: with this release history the new
defaults OOMKill the agent. Causes (agent repo, read in code):
- `internal/helm/collector.go:68-92` appends every page of release Secrets,
  all revisions with full payloads, to one slice before choosing winners.
- `internal/connected/collector.go:594` lists each namespace's Secrets
  unpaged with data; values are dropped only after the full decode.
R7: `helm upgrade --reuse-values` keeps the previous chart's defaults
(Helm v3.20.0 and v4.1.3 `pkg/action/upgrade.go` `reuseValues`:
`chart.Values = oldVals`). Verified from source.

## Live cross-check (2026-12-01, read-only)

Context `kubernetes-admin@shoehorn-dev`, release `shoehorn-k8s-agent-qa`
(chart 0.5.103, image `0.6.003-rc`, 2 replicas, 150Mi limit, cluster mode,
connected + helm on). Up since 2026-11-27 with no OOMKill (one restart,
reason Completed). `kubectl top`: leader 74Mi, standby 13Mi.
Cluster has 85 Secrets; 39 Helm release Secrets (10 releases) totalling
8.6MB base64, largest 861KB; largest namespace 2.6MB of Secrets.
No agent commits touch `internal/helm` or `internal/connected` after the
v0.6.000 tag.

Reading: the live install fits because its Helm history is ~30x smaller than
the minikube case. From the minikube runs, helm-only memory is roughly 2.3x
the release-Secret bytes on top of the base, so on a 150Mi limit the agent
runs out at roughly 30-40MB of Helm release Secret data (e.g. 40 releases x
10 revisions x 100KB). That is an estimate from two data points, not a
measured threshold.
