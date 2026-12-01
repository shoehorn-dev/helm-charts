# Status: default-on connected and Helm discovery

Last updated: 2026-12-01

Branch: `feat/agent-default-on-connected-helm`

## Current state

2026-12-01: unblocked. Anders decided (2026-12-01): fix the agent first and
release it as agent 0.7.1, then ship this chart with the defaults on against
it. Agent work: shoehorn-k8s-agents-worktrees/secret-list-memory-2026-12
(spec specs/secret-list-memory-2026-12/). Final agent build peaks 76-88Mi
at the 150Mi default on 131 large Helm releases + 60 ConfigMaps of 867KB,
where the current agent is OOMKilled.

Chart panel findings fixed since: P-1 (agent side + chart helmValidate),
P-2 (agent side), P-3 wording (values, schema, README, Chart.yaml), P-4/P-5
(checksum script asserts checksum == sha256 of the rendered ConfigMap data;
fails all 10 sets on main), P-6, P-7 (README "Upgrading to 0.7.2"), P-8
(schema bound + changelog), P-9, P-10 (NOTES Discovery line), P-11, P-12,
P-13, P-14 (call-count docs, page size 10). helm unittest 58/58, lint clean,
release_tool check ok (7 entries), checksum 10/10.

Also added: chart refuses agent.helm.namespace outside
agent.kubernetes.namespaces in scopeMode namespaces (helmValidate, tested),
matching the agent's new startup check.

2026-12-01: committed and pushed on feat/agent-default-on-connected-helm,
opened as a draft PR, at Anders' request. The agent fix is
shoehorn-dev/shoehorn-k8s-agents#73.

Blocked until the agent fix ships (needs Anders): merge #73, release it as
agent 0.7.1, set Chart.yaml appVersion to that release (CI refuses an
unpublished image), live upgrade check with the released image, then mark
the PR ready. Do not merge with appVersion 0.6.000: that agent is
OOMKilled with both features on (research file).

Live cross-check (read-only) of the QA cluster: see research file.

## Decisions

- 2026-11-30: User wants discovery features on by default with explicit
  customer opt-out ("connected, manifestmirror and other things should be on
  all the time").
- 2026-11-30: ArgoCD stays opt-in. Defaulting it on would need cluster-wide
  argoproj.io RBAC or break installs without an `argocd` namespace, and would
  collide with Flux users' `fluxcd.enabled`. User: "argocd is what it is".
  Consequence: `manifestMirror` stays default `true` but only acts when ArgoCD
  is enabled (unchanged).
- 2026-11-30: `helm` is included under "other things": it needs only the
  Secret `list` rule that `connected` already adds.
- 2026-11-30: Opt-out renders explicit `"false"` env values (same pattern as
  manifestMirror/nodeInfo), so it holds even if the agent's own default flips.
- 2026-11-30: Fix pre-existing checksum drift (R4) in this change: this change
  flips `SHOEHORN_CONNECTED_ENABLED` for every install, which today would not
  restart the pod. Fixed by making the helper the single source of the
  ConfigMap data.
- 2026-11-30: Chart version 0.7.1 -> 0.8.0 (behavior and RBAC change on upgrade).
- 2026-12-01: Anders: chart version 0.7.2, not 0.8.0.
- 2026-11-30: Schema now types `helm`, `connected`, `manifestMirror`,
  `nodeInfo` (none were in it). A quoted "false" is truthy to the RBAC `if`
  but renders "false" to the agent: Secret grant kept while the feature is
  off. Changelog marks this Breaking for anyone who quoted the value.
- 2026-11-30: Kept the post-0.7.1 `image.tag` changelog entry (it is not in
  the 0.7.1 release block, so it belongs to this release).

## Steps

| Task | State |
|---|---|
| 1. Checksum single source | done |
| 2. Default-on + opt-out | done |
| 3. Docs, schema, release metadata | done |
| 4. Validate, panel, uncertainty | done |

## Review panel (2026-12-01, Sonnet, 9 reviewers)

Reviewers: code-reviewer, security-master, configuration-manager,
quality-assurance-expert, performance-optimizer, api-designer,
exception-handling-master, logging-master, concurrency-expert.
Concurrency: clean (leader-only start/stop, shutdown order holds).
Disagreement resolved: `--reuse-values` keeps the OLD chart's defaults
(Helm v3.20/v4.1.3 `reuseValues` sets `chart.Values = oldVals`, read from
source), so such upgrades keep connected/helm off; plain upgrade and
`--reset-then-reuse-values` apply the new defaults.

### Fix now

| ID | Sev | Pre-existing | Finding | Fix |
|---|---|---|---|---|
| P-1 | Important | No | Scoped mode + Helm default on: agent lists Secrets cluster-wide (`helm.namespace: ""`, collector.go:72) against per-namespace Roles -> Forbidden Warn every 5m, no Helm data. (security S2, logging L1, concurrency N2) | Decision needed: agent iterates SHOEHORN_NAMESPACES vs chart-side. |
| P-2 | Important | No | Default 150Mi limit untested with both on; helm collector holds every release-revision Secret, connected lists Secrets unpaged per namespace. (perf P1, config F1, exc F4) | Measure live, then size the default. |
| P-3 | Important | Wording yes | Docs say "Secrets in the watched namespaces"; in cluster mode the ClusterRole covers ALL namespaces. (security S1) | Reword values.yaml, README, schema, Chart.yaml. |
| P-4 | Important | No | Checksum script: a case whose render fails yields "" != DEFAULT -> "ok". (QA-1, exc F5/F6) | Capture first; fail on render error or empty checksum. |
| P-5 | Important | No | Checksum script lists cases by hand; misses many conditional keys and can drift. (QA-2, code N2) | Derive every ConfigMap key from a full render; require each to move the checksum. |
| P-6 | Important | No | Scoped opt-out combinations and helm.namespace/interval values untested. (QA-3, QA-4) | Add tests. |
| P-7 | Important | No | No upgrade note in README: RBAC widening, quoted booleans, `--reuse-values` keeps old defaults. (api A1, exc F2) | README "Upgrading to 0.7.2". |
| P-8 | Important | No | `helm.interval` pattern rejects valid Go durations (1h30m) and does not bound 30s-1h; a leftover `2h` now crash-loops. Not in changelog. (api A2, config F2/F3) | Pattern matching the agent's accepted range; changelog. |
| P-9 | Important | Partly | Typos (`agent.helm.enable`) silently ignored -> opt-out fails open; `--set agent.helm=null` / `enabled=null` give a raw nil-pointer error or a bare key. (api A3, exc F1/F2) | Schema: `additionalProperties: false` + `required: [enabled]` on the four toggles; agent requires them. |
| P-10 | Important | No | NOTES.txt says nothing about discovery being on / Secret grant / opt-out. (logging L2) | Add a line. |
| P-11 | Nit | No | `kubeAPILimitsEnv` comment line too long. (code N1) | Rewrap. |
| P-12 | Nit | No | Opt-out sentence buried in SECURITY comment. (api A4) | Own line. |
| P-13 | Nit | Yes | `manifestMirror` "on by default" reads active without ArgoCD. (api A5) | Header wording. |
| P-14 | Nit | Yes | README API-call / restart guidance thin now that connected is default (perf P2, P5). | README lines. |
| P-15 | Nit | Yes | large-cluster example 512Mi vs its own comment; Secret size not in sizing. (perf P3) | Fold into P-2 result. |

### Follow-up (agent repo, pre-existing, not this change)

| ID | Sev | Finding |
|---|---|---|
| AG-1 | Nit | Helm pusher logs Warn per attempt + Error; "retrying" Info could be Debug (logging L3). |
| AG-2 | Nit | "configuration loaded" omits helm/connected flags (logging L4). |
| AG-3 | Nit | Helm snapshot not drained on shutdown (concurrency N1). |
| AG-4 | Nit | Helm scan is a cluster-wide Secret read every 5m on the apiserver (perf P4). |

(AG items depend on the P-1/P-2 decisions; they may move to fix-now.)

## Follow-ups

None yet; see panel table.
