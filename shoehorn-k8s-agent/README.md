# Shoehorn Kubernetes Agent

Discovers Kubernetes workloads and GitOps applications, then syncs them to Shoehorn for the service catalog and dependency map.

## TL;DR

Get an API token from your Shoehorn portal at `/admin/integrations/clusters`, then:

```bash
helm install shoehorn-k8s-agent oci://ghcr.io/shoehorn-dev/helm-charts/shoehorn-k8s-agent \
  --namespace shoehorn --create-namespace \
  --set shoehorn.apiURL=https://shoehorn.example.com \
  --set shoehorn.apiToken=sha_your_token_here \
  --set shoehorn.cluster.id=prod-us-east-1
```

## Introduction

This chart deploys the Shoehorn Kubernetes agent on a Kubernetes cluster using [Helm](https://helm.sh). The agent runs as a Deployment with leader election for HA.

The agent image is published to [`docker.io/shoehorned/shoehorn-k8s-agent`](https://hub.docker.com/r/shoehorned/shoehorn-k8s-agent). The chart is published to `oci://ghcr.io/shoehorn-dev/helm-charts/shoehorn-k8s-agent`.

## Prerequisites

- Kubernetes 1.24+
- Helm 4.0+
- A Shoehorn API token (generated in the portal)
- metrics-server (optional, for `full` monitoring level)
- ArgoCD or FluxCD installed (optional, for GitOps integration)
- Cilium CNI (optional, for `CiliumNetworkPolicy` visibility)

## Installing the Chart

The chart needs three things: a Shoehorn API URL, an API token, and a cluster ID.

**Inline token (chart creates the Secret):**

```bash
helm install shoehorn-k8s-agent oci://ghcr.io/shoehorn-dev/helm-charts/shoehorn-k8s-agent \
  --namespace shoehorn --create-namespace \
  --set shoehorn.apiURL=https://shoehorn.example.com \
  --set shoehorn.apiToken=sha_your_token_here \
  --set shoehorn.cluster.id=prod-us-east-1
```

**Existing Secret (kubectl, ESO, Vault, etc.):**

```bash
kubectl create secret generic shoehorn-agent-credentials -n shoehorn \
  --from-literal=api-token=sha_your_token_here

helm install shoehorn-k8s-agent oci://ghcr.io/shoehorn-dev/helm-charts/shoehorn-k8s-agent \
  --namespace shoehorn --create-namespace \
  --set shoehorn.apiURL=https://shoehorn.example.com \
  --set shoehorn.existingSecret=shoehorn-agent-credentials \
  --set shoehorn.cluster.id=prod-us-east-1
```

When `existingSecret` is set, the chart references your Secret instead of creating one. Use `secretMappings` to override the key names if yours differ from the chart defaults.

Example values files ship with the chart:

| File | Use |
|---|---|
| [`examples/values-minimal.yaml`](examples/values-minimal.yaml) | Quick start with required values only |
| [`examples/values-production.yaml`](examples/values-production.yaml) | 3 replicas, anti-affinity, security hardening |
| [`examples/values-filtered.yaml`](examples/values-filtered.yaml) | Namespace and resource filtering |
| [`examples/values-annotations.yaml`](examples/values-annotations.yaml) | Annotation-based monitoring + Pod watching |
| [`examples/values-large-cluster.yaml`](examples/values-large-cluster.yaml) | Tuned channel and rate limits for 200+ node clusters |
| [`examples/values-scoped.yaml`](examples/values-scoped.yaml) | Namespace-scoped watching with per-namespace RBAC (one install per tenant) |

## Uninstalling the Chart

```bash
helm uninstall shoehorn-k8s-agent -n shoehorn
```

## Configuration

The full parameter list lives in [`values.yaml`](values.yaml), with [`values.schema.json`](values.schema.json) for IDE autocompletion and template-time validation. Key parameters:

### Required

| Parameter | Description |
|---|---|
| `shoehorn.apiURL` | Shoehorn API endpoint |
| `shoehorn.apiToken` | API token (or use `shoehorn.existingSecret`) |
| `shoehorn.cluster.id` | Unique cluster identifier |

The chart fails template rendering if any of these are missing, with a clear error in `helm install` output.

### Cluster identity

| Parameter | Description | Default |
|---|---|---|
| `shoehorn.cluster.name` | Display name | falls back to `cluster.id` |
| `shoehorn.cluster.provider` | Cloud provider (auto-detected if empty) | `""` |
| `shoehorn.cluster.region` | Cloud region (auto-detected if empty) | `""` |
| `shoehorn.cluster.environment` | Deployment environment, e.g. production, staging | `""` |
| `annotations.shoehorn.team` | Team owner annotation (`shoehorn.dev/team`) | `""` |

### Watching

| Parameter | Description | Default |
|---|---|---|
| `agent.kubernetes.namespaces` | Namespaces to watch (empty = all) | `[]` |
| `agent.kubernetes.excludeNamespaces` | Namespaces to skip | `[]` |
| `agent.kubernetes.labelSelector` | Label selector filter | `""` |
| `agent.kubernetes.watchedKinds` | Resource kinds to watch (empty = defaults, includes Pod) | `[]` |
| `agent.kubernetes.scopeMode` | `cluster` (cluster-wide watch) or `namespaces` (one watch per namespace, per-namespace RBAC) | `cluster` |
| `agent.kubernetes.apiQPS` | Kubernetes API requests per second for the agent's client (empty = agent default 50; negative turns client-side limiting off) | `""` |
| `agent.kubernetes.apiBurst` | Kubernetes API request burst (empty = agent default 100) | `""` |

`namespaces` and `excludeNamespaces` are mutually exclusive: when `namespaces` is set, `excludeNamespaces` is ignored. NetworkPolicy and CiliumNetworkPolicy informers are always on and unaffected by `watchedKinds`.

`apiQPS` and `apiBurst` limit the agent's own Kubernetes API calls. They are separate from `agent.rateLimit`, which limits how many watched events a second enter the agent.
- With connected resources on, a push makes about 2 + 7 × (namespaces in the push) calls, one at a time, plus one more for every further 10 ConfigMaps or 10 Secrets in a namespace (they are read 10 at a time to bound memory). A push therefore takes the limiter's wait plus every call's response time.
- On clusters with many namespaces, raise the limit so a large push finishes quickly, and inside the agent's 20-second shutdown window. The API server's priority and fairness still protect the server.

With `scopeMode: cluster` (the default), the agent watches the whole cluster and filters to `namespaces` in-process. With `scopeMode: namespaces` it runs one watch per entry in `namespaces` (which must be non-empty) and the chart swaps the cluster-wide ClusterRole for a Role in each watched namespace plus a minimal ClusterRole. Use it to run one install per tenant on a shared cluster. See [`examples/values-scoped.yaml`](examples/values-scoped.yaml).

### Monitoring levels

Set the cluster-wide default with `agent.annotations.defaultLevel`, override per resource with the `shoehorn.dev/monitoring-level` annotation.

| Level | What it collects | Overhead |
|---|---|---|
| `basic` (default) | Workload status, replica counts, image info | Low |
| `detailed` | + restart counts, container states, pod conditions | Medium |
| `full` | + CPU/memory metrics and recommendations (needs metrics-server) | High |

Set `agent.annotations.defaultBehavior` to `require-annotation` for opt-in monitoring, or `monitor-none` to disable cluster-wide.

Per-resource annotations:

| Annotation | Values |
|---|---|
| `shoehorn.dev/monitor` | `"true"` / `"false"` |
| `shoehorn.dev/monitoring-level` | `"basic"` / `"detailed"` / `"full"` |
| `shoehorn.dev/scrape-interval` | duration (e.g. `"30s"`) |
| `shoehorn.dev/collect-pod-metrics` | `"true"` / `"false"` |
| `shoehorn.dev/collect-events` | `"true"` / `"false"` |

### Connected-resource and Helm release discovery (broader RBAC)

Both are on by default. Set either to `false` to turn it off; they are independent of each other.

| Parameter | What it adds | Default |
|---|---|---|
| `agent.connected.enabled` | Resolves Services, ConfigMaps, Secrets, ServiceAccounts, RoleBindings, ClusterRoleBindings, Roles, ClusterRoles, and PVCs connected to each workload | `true` |
| `agent.helm.enabled` | Reads `helm.sh/release.v1` Secrets to surface Helm releases and the resources each one manages | `true` |
| `agent.helm.namespace` | Namespace to scan for release Secrets. `""` scans all namespaces, or with `scopeMode: namespaces` the watched namespaces; there a set value must be one of `agent.kubernetes.namespaces` | `""` |
| `agent.helm.interval` | How often the agent rescans for releases: 30s to 3600s, 1m to 60m, or 1h, in a single unit | `5m` |

**SECURITY:** both grant `list` on Secrets, and Kubernetes' `list` on Secrets returns full secret data, not just names. In the default cluster scope mode the grant is cluster-wide: every namespace, `kube-system` included, whatever `agent.kubernetes.namespaces` filters. With `agent.kubernetes.scopeMode: namespaces` it covers only the listed namespaces. With `agent.connected.enabled`, the agent only ever transmits Secret *key names*, never values, but the RBAC grant still allows reading them. `agent.helm.enabled` only reads `helm.sh/release.v1` Secrets, but the RBAC grant covers every Secret in scope. The Secret rule is removed only when both are `false`. If your policy forbids the agent from reading Secrets, turn both off:

```yaml
agent:
  connected:
    enabled: false
  helm:
    enabled: false
```

### High availability

| Parameter | Description | Default |
|---|---|---|
| `replicaCount` | Replicas (use 3 for HA) | `1` |
| `podDisruptionBudget.enabled` | PDB, created only when `replicaCount` is 2 or more | `true` |
| `podDisruptionBudget.maxUnavailable` | Agent pods, or a percentage such as `25%`, that may be down at once | `1` |
| `podDisruptionBudget.minAvailable` | Agent pods, or a percentage, that must stay up; takes precedence over `maxUnavailable` | |

Without leader election, multiple replicas would emit duplicate events.

### GitOps

| Parameter | Description | Default |
|---|---|---|
| `agent.gitops.argocd.enabled` | The one knob to turn on ArgoCD drift detection; grants the needed in-cluster RBAC automatically | `false` |
| `agent.gitops.fluxcd.enabled` | The one knob to turn on FluxCD drift detection | `false` |
| `agent.gitops.tool` | Legacy override: `argocd`, `fluxcd`, or `""`. Still works and renders byte-identically to the flags above. Non-empty, it takes precedence over `argocd.enabled`/`fluxcd.enabled`; leave it `""` and use those instead | `""` |
| `agent.gitops.watchAllNamespaces` | `false` = scoped Role on the tool's namespace; `true` = ClusterRole | `false` |
| `agent.gitops.argocd.namespace` | | `argocd` |
| `agent.gitops.argocd.serverURL` | Optional; only adds an "open in Argo CD" link in the Shoehorn UI | `""` |
| `agent.gitops.fluxcd.namespace` | | `flux-system` |
| `agent.gitops.commandPollInterval` | How often the agent sends GitOps changes to Shoehorn. The name is older than what it does | `30s` |
| `agent.manifestMirror.enabled` | Send sanitized ArgoCD Application manifests to Shoehorn for MCP. Secrets, env values and credential-bearing fields are stripped in the cluster first. Needs `agent.gitops.argocd.enabled` (reuses its watch, no extra RBAC). Nothing is stored until the platform sets `MANIFEST_MIRROR_ENABLED`. Set `false` to stop sending | `true` |

The render fails fast on a bad combination: enabling both `argocd.enabled` and `fluxcd.enabled`, an `agent.gitops.tool` outside `argocd`/`fluxcd`/`""`, or setting `argocd.serverURL` while ArgoCD isn't the effective tool.

GitOps watching is independent of workload watching. Enable one without changing the other. Neither tool needs a token: the agent watches the Argo CD and Flux custom resources directly.

### Resources and image

| Parameter | Default |
|---|---|
| `image.registry` | `docker.io` |
| `image.repository` | `shoehorned/shoehorn-k8s-agent` |
| `image.tag` | `v<.Chart.AppVersion>` |
| `resources.limits` | `100m` CPU / `150Mi` memory |
| `resources.requests` | `30m` CPU / `80Mi` memory |

### Agent runtime

| Parameter | Default |
|---|---|
| `agent.logLevel` / `logFormat` | `info` / `json` |
| `agent.batchInterval` / `batchSize` | `30s` / `100` |
| `agent.heartbeatInterval` | `5m` |
| `agent.fullSyncMaxWait` | `""` (agent default 15m; 1m to 24h). How long the startup full sync may wait for Shoehorn before giving up; bounds the agent's memory during an outage |
| `agent.metrics.sampleInterval` | `5m` |
| `agent.metrics.windowHours` | `168` (7 days) |
| `agent.proxy.httpsProxy` | `""`. Egress proxy for the agent's calls to Shoehorn, for example `http://proxy.example.com:3128`. `agent.proxy.httpProxy` is for an `http://` `shoehorn.apiURL`, where the proxy can read the agent's token: prefer `https://`, or keep an in-cluster URL off the proxy with `noProxy`. No credentials in the URL |
| `agent.proxy.noProxy` | `""`. More hosts, domains or CIDRs to keep off the proxy, comma separated. The cluster's API server, `.svc` and `.cluster.local` are always kept off it. Works alone too: if your cluster sets a proxy on every pod, list the Shoehorn host to reach it directly |
| `agent.nodeInfo.enabled` | `true`. Per-node version facts and the control-plane version for the Infrastructure CVE inventory |
| `agent.containerConfig.enabled` | `true`. Each workload's image, command and args, probes, resources and env var names, for drift and diagnosis. Env values are never sent; secret-looking values in command, args and probes are redacted. Set `false` if containers take secrets on the command line |
| `terminationGracePeriodSeconds` | `45` (the agent pushes its last batch for up to 25s, then releases its lease) |

## Common scenarios

### Only watch production

```bash
--set agent.kubernetes.namespaces={prod,prod-east,prod-west}
```

### Skip system namespaces

```bash
--set agent.kubernetes.excludeNamespaces={kube-system,kube-public,kube-node-lease}
```

### Opt-in monitoring (annotation required)

```bash
--set agent.annotations.defaultBehavior=require-annotation
```

Then on each workload:

```yaml
metadata:
  annotations:
    shoehorn.dev/monitor: "true"
    shoehorn.dev/monitoring-level: "detailed"
```

### ArgoCD with cluster-wide watch

```bash
helm install shoehorn-k8s-agent oci://ghcr.io/shoehorn-dev/helm-charts/shoehorn-k8s-agent \
  -f examples/values-production.yaml \
  --set shoehorn.apiToken=sha_... \
  --set agent.gitops.argocd.enabled=true \
  --set agent.gitops.argocd.serverURL=https://argocd.example.com \
  --set agent.gitops.watchAllNamespaces=true
```

### FluxCD

```bash
--set agent.gitops.fluxcd.enabled=true
```

No token needed. Add `--set agent.gitops.watchAllNamespaces=true` if Flux resources are spread across tenant namespaces.

## RBAC

The chart creates a ClusterRole with read-only access:

| API Group | Resources | Purpose |
|---|---|---|
| `apps` | deployments, statefulsets, daemonsets | Workload discovery |
| `apps` | replicasets, controllerrevisions | Recent revisions of each workload, with their container config; removed with `agent.containerConfig.enabled=false` |
| `batch` | cronjobs, jobs | Batch workloads |
| `""` (core) | namespaces, nodes, pods, services, events | Core resources |
| `networking.k8s.io` | ingresses, networkpolicies | NetworkPolicy visibility. Ingresses are no longer watched; the permission stays for older agents, which need it to start |
| `cilium.io` | ciliumnetworkpolicies, ciliumclusterwidenetworkpolicies | Cilium visibility (skipped if CRDs missing) |
| `metrics.k8s.io` | pods | Resource usage (needs metrics-server) |
| `""` (core) | secrets (`list` only) | Helm release and connected-resource discovery; removed when both `agent.helm.enabled` and `agent.connected.enabled` are `false` |
| `""` (core) | serviceaccounts, configmaps, persistentvolumeclaims | Connected-resource discovery; removed with `agent.connected.enabled=false` |
| `rbac.authorization.k8s.io` | roles, rolebindings, clusterroles, clusterrolebindings | Connected-resource discovery; removed with `agent.connected.enabled=false` |
| `coordination.k8s.io` | leases | Leader election |

When `agent.gitops.watchAllNamespaces=true`, additional CRD access is added for ArgoCD (`argoproj.io`) or FluxCD (`kustomize.toolkit.fluxcd.io`, `helm.toolkit.fluxcd.io`, `source.toolkit.fluxcd.io`). When `watchAllNamespaces=false`, the chart creates a namespaced `Role` instead, scoped to the tool's namespace.

### Namespace-scoped RBAC

With `agent.kubernetes.scopeMode: namespaces`, the cluster-wide ClusterRole is replaced by:

- A `Role` plus `RoleBinding` in each watched namespace, carrying the workload, networking, Cilium, and metrics rules, the Secret-list rule (while `agent.helm.enabled` or `agent.connected.enabled` is on), and the connected-resource rules for ServiceAccounts, ConfigMaps, PVCs, Roles, and RoleBindings (while `agent.connected.enabled` is on).
- A `Role` plus `RoleBinding` for leader-election leases in the release namespace.
- A minimal ClusterRole (`<release>-scoped`) granting `get` on the listed namespaces by name, read-only `nodes` (node count and provider detection), and read access to cluster-scoped Cilium policies. The node and Cilium rules are read-only and not tenant-sensitive; drop them from your copy if policy forbids cluster-scoped reads, and the agent degrades gracefully. While `agent.connected.enabled` is on, it also grants `get` and `list` on ClusterRoles and ClusterRoleBindings; set it to `false` to keep the scoped install free of those cluster-wide reads.

## Upgrading

```bash
helm upgrade shoehorn-k8s-agent oci://ghcr.io/shoehorn-dev/helm-charts/shoehorn-k8s-agent \
  -n shoehorn -f custom-values.yaml --wait

helm history shoehorn-k8s-agent -n shoehorn
helm rollback shoehorn-k8s-agent 1 -n shoehorn
```

### Upgrading to 0.7.2

- **Installs agent v0.7.1.** If you pin `image.tag`, move it to `v0.7.1`. With discovery on, an agent older than v0.7.1 can run out of memory on a cluster with many Helm releases or large ConfigMaps.
- **Discovery is on by default.** `agent.connected.enabled` and `agent.helm.enabled` now default to `true`. If you never set them, the upgrade gives the agent `list` on Secrets (cluster-wide in the default scope mode) and read access to ServiceAccounts, ConfigMaps, PVCs and RBAC objects. To keep the previous RBAC, set both to `false` (see [Connected-resource and Helm release discovery](#connected-resource-and-helm-release-discovery-broader-rbac)).
- **`--reuse-values` keeps the old defaults.** Helm's `--reuse-values` reuses the previous chart version's defaults, so discovery stays off after such an upgrade. A plain `helm upgrade -f your-values.yaml`, or `--reset-then-reuse-values`, applies the new defaults.
- **Booleans must be booleans.** `agent.connected.enabled`, `agent.helm.enabled`, `agent.manifestMirror.enabled`, `agent.nodeInfo.enabled` and `agent.containerConfig.enabled` reject quoted values such as `"false"`, and the five blocks reject unknown keys, so a misspelt opt-out fails the install instead of being ignored.
- **`agent.helm.interval`** must be 30s to 3600s, 1m to 60m, or 1h, in a single unit; the agent refused anything else at startup.
- **Every config change restarts the agent.** Some values (cluster provider, region and environment, the channel sizes, `resyncPeriod`, `rateLimit`, `rateBurst`, `fullSyncMaxWait`, `connected`, `manifestMirror`, `nodeInfo`) used to update the ConfigMap without a restart. They now restart the agent, as the rest did.

## Troubleshooting

```bash
kubectl get pods -n shoehorn
kubectl logs -n shoehorn -l app.kubernetes.io/name=shoehorn-k8s-agent
kubectl describe pod -n shoehorn <pod-name>

# Verify the credentials Secret
kubectl get secret -n shoehorn -o name | grep shoehorn-agent
```

## Support

- Documentation: <https://docs.shoehorn.dev>
- Source: <https://github.com/shoehorn-dev/helm-charts>
- Issues: <https://github.com/shoehorn-dev/helm-charts/issues>

## License

Apache-2.0
