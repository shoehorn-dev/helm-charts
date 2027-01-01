# Shoehorn

Self-hosted Intelligent Developer Platform on Kubernetes. Service catalog, scorecards, golden paths, TechDocs, and workflow automation.

## TL;DR

```bash
# 1. Create namespace and the credential secret.
kubectl create namespace shoehorn

# auth_encryption_key and secrets_encryption_key must each be the base64
# encoding of exactly 32 bytes: use `openssl rand -base64 32`. The API exits at
# startup on any other length. The database passwords can be anything.
kubectl create secret generic shoehorn-credentials -n shoehorn \
  --from-literal=postgres_password="$(openssl rand -hex 24)" \
  --from-literal=db_password="$(openssl rand -hex 24)" \
  --from-literal=valkey_password="$(openssl rand -base64 24)" \
  --from-literal=meilisearch_master_key="$(openssl rand -hex 32)" \
  --from-literal=jwt_secret="$(openssl rand -hex 32)" \
  --from-literal=auth_encryption_key="$(openssl rand -base64 32)" \
  --from-literal=secrets_encryption_key="$(openssl rand -base64 32)"

# 2. Install. Replace YOUR_* placeholders with values from your Zitadel project
#    (or switch to auth.provider=okta and use auth.okta.* instead). The API
#    fetches the IdP's OIDC discovery document at startup and won't become
#    ready until it can, so these have to point at a real, reachable instance.
#    If your cluster has no default StorageClass, add --set global.storageClass=YOUR_CLASS.
helm install shoehorn oci://ghcr.io/shoehorn-dev/helm-charts/shoehorn \
  --namespace shoehorn \
  --set secret.defaultName=shoehorn-credentials \
  --set global.domain=idp.example.com \
  --set global.organization.slug=my-company \
  --set global.organization.name="My Company" \
  --set auth.zitadel.projectId=YOUR_ZITADEL_PROJECT_ID \
  --set auth.zitadel.clientId=YOUR_ZITADEL_CLIENT_ID \
  --set auth.zitadel.externalUrl=https://YOUR_INSTANCE.zitadel.cloud \
  --wait
```

The `--set` values above are the minimum the chart requires beyond credentials. The full example with comments lives at [`examples/values-minimal.yaml`](examples/values-minimal.yaml).

## Introduction

This chart deploys Shoehorn on a Kubernetes cluster using the [Helm](https://helm.sh) package manager. It bundles the Shoehorn microservices (api, web, worker, crawler, forge) and the Cerbos policy engine, along with PostgreSQL, Valkey, Meilisearch, and Redpanda.

Container images live on [Docker Hub](https://hub.docker.com/u/shoehorned). The chart is published to `oci://ghcr.io/shoehorn-dev/helm-charts/shoehorn`.

## Prerequisites

- Kubernetes 1.24+
- Helm 4.0+
- An ingress controller. Traefik or Envoy Gateway recommended. If you don't have one yet, install Traefik:
  ```bash
  helm repo add traefik https://traefik.github.io/charts
  helm install traefik traefik/traefik --namespace traefik --create-namespace --version 36.0.0
  ```
  `ingressRoute.enabled` is on by default, and the chart refuses to install when the Traefik CRDs are missing. To install without any ingress, set `--set ingressRoute.enabled=false --set ingress.enabled=false`. `kubectl port-forward` then reaches the pods for health checks, but nobody can sign in: login only completes over the HTTPS callback on `global.domain`.
- cert-manager (optional, for automatic TLS). Install [out-of-band](#cert-manager-bundling-is-unsupported).
- A Kubernetes Secret with credentials (see [Secrets](#secrets)). On Windows without `openssl`, see [Generating secrets on Windows](#generating-secrets-on-windows).

## Installing the Chart

```bash
helm install shoehorn oci://ghcr.io/shoehorn-dev/helm-charts/shoehorn \
  --namespace shoehorn --create-namespace \
  --values custom-values.yaml \
  --wait
```

Example values files ship with the chart:

- [`examples/values-minimal.yaml`](examples/values-minimal.yaml): single Secret, chart defaults everywhere else
- [`examples/values-production.yaml`](examples/values-production.yaml): replicas, resources and autoscaling for production, every Secret ref spelled out
- [`examples/values-production-tls.yaml`](examples/values-production-tls.yaml): gRPC mTLS between services through cert-manager, HTTPS ingress
- [`examples/values-external-db.yaml`](examples/values-external-db.yaml): managed PostgreSQL, Valkey, Meilisearch and Kafka instead of the bundled ones
- [`examples/values-eso-vault.yaml`](examples/values-eso-vault.yaml): per-credential Secrets via External Secrets Operator + Vault
- [`examples/values-okta.yaml`](examples/values-okta.yaml), [`examples/values-entraid.yaml`](examples/values-entraid.yaml), [`examples/values-keycloak.yaml`](examples/values-keycloak.yaml): one per identity provider

Verify the install:

```bash
kubectl get pods -n shoehorn
kubectl get ingressroute -n shoehorn   # or: kubectl get ingress -n shoehorn
```

## Uninstalling the Chart

```bash
helm uninstall shoehorn -n shoehorn
```

The PostgreSQL StatefulSet carries `helm.sh/resource-policy: keep`, so the database keeps running after `helm uninstall`. A reinstall under the same release name and namespace picks it up again with its data. The `shoehorn-backend-overrides` ConfigMap is kept the same way, and Kubernetes never deletes a StatefulSet's PVCs on its own, so the Meilisearch, Valkey and Redpanda volumes stay too.

To drop the database explicitly:

```bash
kubectl delete sts -n shoehorn shoehorn-postgresql
kubectl delete pvc -n shoehorn --all
kubectl delete namespace shoehorn
```

## Secrets

The chart never creates credential Secrets. It only references them. (The two exceptions hold no platform credentials: image pull Secrets when `registryCredentials.enabled` is set, and the certificate Secrets cert-manager writes when TLS is on.) Each credential has a typed `*SecretRef` block matching Kubernetes' native `valueFrom.secretKeyRef`:

```yaml
<thing>SecretRef:
  name: <kubernetes-secret-name>   # optional if secret.defaultName is set
  key:  <key-inside-secret>
```

Two workflows:

**One Secret for everything.** Set `secret.defaultName: shoehorn-credentials`. Every `*SecretRef` falls back to that name, so each ref only needs `key:` (and most defaults already match the keys in the TL;DR `kubectl` command).

**Per-credential Secrets.** Set `name:` explicitly on each ref. Useful with External Secrets Operator, Sealed Secrets, or Vault when each credential domain syncs from its own upstream path.

### Credentials reference

| Env var | Values path | Notes |
|---|---|---|
| `POSTGRES_PASSWORD` | `postgresql.superuserPasswordSecretRef` | Required. `shoehorn_user`, runs migrations |
| `DB_PASSWORD` | `postgresql.passwordSecretRef` | Required. `app_user`, runtime queries |
| `VALKEY_PASSWORD` | `valkey.passwordSecretRef` | |
| `MEILI_MASTER_KEY`, `MEILISEARCH_MASTER_KEY` | `meilisearch.masterKeySecretRef` | Same value used by the server and its clients |
| `JWT_SECRET` | `auth.session.jwtSecretRef` | Required |
| `AUTH_ENCRYPTION_KEY` | `auth.session.encryptionKeyRef` | Required. Base64 of exactly 32 bytes |
| `SECRETS_ENCRYPTION_KEY` | `auth.session.secretsEncryptionKeyRef` | Required. Base64 of exactly 32 bytes |
| `ZITADEL_SERVICE_USER_PAT` | `auth.zitadel.serviceUserPatSecretRef` | Optional, for orgdata sync |
| `OKTA_CLIENT_SECRET` | `auth.okta.clientSecretRef` | Required when `auth.provider=okta` |
| `OKTA_API_TOKEN` | `auth.okta.apiTokenSecretRef` | Optional, for Okta orgdata sync |
| `ENTRA_CLIENT_SECRET` | `auth.entraId.clientSecretRef` | Required when `auth.provider=entra-id` |
| `KEYCLOAK_CLIENT_SECRET` | `auth.keycloak.clientSecretRef` | Required when `auth.provider=keycloak` |
| `KEYCLOAK_ADMIN_CLIENT_SECRET` | `auth.keycloak.adminClientSecretRef` | Optional, for Keycloak orgdata sync |
| `UPCLOUD_TOKEN` | `cloudProviders.upcloud.tokenSecretRef` | Required when `cloudProviders.upcloud.enabled` |
| `ADVISORIES_HTTPS_PROXY` | `crawler.advisories.httpsProxySecretRef` | Optional, for an advisory proxy URL with a password |
| `SMTP_PASSWORD` | `smtp.passwordSecretRef` | Required when `smtp.enabled` |
| `ADDONS_HTTPS_PROXY` | `addons.httpsProxySecretRef` | Optional, for an addon proxy URL with a password |
| `NOTIFICATIONS_SECRET_<NAME>` | `notifications.secrets[].secretRef` | One per entry, referenced from a subscription as `secret://<name>` |

`global.tracing.caSecretRef` and `crawler.advisories.caSecretRef` use the same `name`/`key` shape, but the CA is mounted as a file instead of an env var.

Public identifiers (`auth.github.appId`, `auth.github.installationId`, `auth.zitadel.projectId`, `auth.zitadel.clientId`) are plain values, not Secret references.

### Generating secrets on Windows

The TL;DR uses `openssl rand`, which isn't on stock Windows. PowerShell equivalent (works on Windows PowerShell 5.1 and PowerShell 7):

```powershell
function New-Bytes  { param([int]$Count) $b = New-Object byte[] $Count; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b); return ,$b }
function New-Hex    { param([int]$Bytes) [BitConverter]::ToString((New-Bytes $Bytes)).Replace('-', '').ToLower() }
function New-Base64 { param([int]$Bytes) [Convert]::ToBase64String((New-Bytes $Bytes)) }

kubectl create secret generic shoehorn-credentials -n shoehorn `
  --from-literal=postgres_password=(New-Hex 24) `
  --from-literal=db_password=(New-Hex 24) `
  --from-literal=valkey_password=(New-Hex 24) `
  --from-literal=meilisearch_master_key=(New-Hex 32) `
  --from-literal=jwt_secret=(New-Hex 32) `
  --from-literal=auth_encryption_key=(New-Base64 32) `
  --from-literal=secrets_encryption_key=(New-Base64 32)
```

### File-based credentials

GitHub App private keys must land on disk as files. Mount them via `extraVolumes` and `extraVolumeMounts`:

```yaml
extraVolumes:
- name: github-private-key
  secret:
    secretName: shoehorn-credentials
    items:
    - key: github_app_private_key
      path: private-key

extraVolumeMounts:
- name: github-private-key
  mountPath: /var/secrets/github
  readOnly: true
```

## Configuration

The full parameter list lives in [`values.yaml`](values.yaml), with a [`values.schema.json`](values.schema.json) for IDE autocompletion and template-time validation.

Key parameters:

| Parameter | Description | Default |
|---|---|---|
| `global.domain` | Hostname users reach Shoehorn at, e.g. `idp.acme.internal`. The chart fails fast if it's empty or left at the `idp.example.com` placeholder | _(required)_ |
| `global.organization.slug` | URL-safe org identifier (required) | `""` |
| `global.storageClass` | Default storage class for PVCs | `""` |
| `global.annotations` | Catalog annotations (`shoehorn.dev/` prefixed) applied to every workload; per-service `<svc>.annotations` keys override | `{}` |
| `secret.defaultName` | Fallback Secret name for refs without `name:` | `""` |
| `auth.provider` | `zitadel`, `okta`, `entra-id`, or `keycloak` | `zitadel` |
| `auth.audience` | Expected JWT audience. Empty uses the provider's client_id, or `api://default` on Okta's default authorization server. Required for Keycloak | `""` |
| `ingressRoute.enabled` | Traefik IngressRoute | `true` |
| `ingress.enabled` | Standard Kubernetes Ingress | `false` |
| `httpRoute.apiRequestTimeout` | Request timeout on the API and MCP routes (Gateway API v1.2+); `""` keeps the gateway's default | `40s` |
| `api.terminationGracePeriodSeconds` | Seconds Kubernetes waits before killing an API pod; at least 45: the API's 35s shutdown wait plus about 10s of cleanup | `45` |
| `postgresql.persistence.size` | PVC size | `20Gi` |
| `postgresql.external.enabled` | Use external PostgreSQL (18 or 19) | `false` |
| `postgresql.external.host` | External PostgreSQL host | `""` |
| `postgresql.external.port` | External PostgreSQL port | `5432` |
| `postgresql.external.database` | Database the services use | `shoehorn` |
| `postgresql.external.user` | User that runs migrations (its password in `postgresql.superuserPasswordSecretRef`) | `shoehorn_user` |
| `valkey.external.enabled` | Use external Redis/Valkey | `false` |
| `meilisearch.external.enabled` | Use Meilisearch Cloud | `false` |
| `redpanda.external.enabled` | Use external Kafka/Redpanda | `false` |
| `redpanda.external.brokers` | Comma-separated `host:port` list of the external brokers | `""` |
| `redpanda.external.tls.enabled` | Connect to the external brokers over TLS. Needs Shoehorn 0.7.1 or later | `false` |
| `redpanda.external.tls.caSecretRef` | Secret `name` and `key` of the CA that signed the brokers' certificates. An empty `key` trusts the system roots | `{}` |
| `redpanda.external.tls.clientCertSecretRef` | Secret `name`, `certKey` and `keyKey` of a client certificate, for brokers that require mTLS | `{}` |
| `redpanda.topicPartitions` | Partitions per topic. Keep at `1` on the bundled broker | `1` |
| `redpanda.replicationFactor` | Replication factor for created topics. Keep at `1` on the bundled broker | `1` |
| `redpanda.topicRetentionMs` | Topic retention window, ms | `86400000` |
| `redpanda.topicRetentionBytes` | Topic retention cap per partition, bytes | `134217728` |
| `redpanda.developerMode` | Run Redpanda in developer mode (no fsync) | `false` |
| `smtp.enabled` | SMTP delivery | `false` |
| `addons.enabled` | Whether [addons](#addons) run | `true` |
| `addons.privateHosts` | Hosts on your private network that addons may call | `[]` |
| `addons.httpsProxy` | Proxy for addons' HTTP calls, such as `http://proxy.example.com:3128`. The pod's `HTTPS_PROXY` isn't used | `""` |
| `addons.httpsProxySecretRef` | Secret `name` and `key` for a proxy URL with a password. Wins over `httpsProxy` | unset |
| `addons.maxMemoryMb` | Most memory one addon run may use, 32 to 512. Raise `api.resources.limits.memory` with it: addon runs share 45% of that limit | `128` |
| `addons.maxRouteSeconds` | Longest an addon route call, webhook call or read may take, 1 to 30 | `30` |
| `addons.maxHttpPerMinute` | Most HTTP requests one addon may make a minute, 1 to 3000 | `300` |
| `global.tracing.enabled` | OpenTelemetry tracing | `false` |
| `global.tracing.otlpEndpoint` | OTLP gRPC endpoint of your collector | `""` |
| `global.tracing.caSecretRef` | Secret `name` and `key` holding the PEM CA that signed the collector's certificate. Needed outside development unless `global.mtls.enabled` and the mesh CA signed it | unset |
| `global.mtls.enabled` | gRPC mTLS between services | `false` |
| `auth.orgdata.enabled` | Sync users and teams from IdPs | `false` |
| `crawler.advisories.enabled` | Read public CVE advisories from `api.github.com` and `kubernetes.io` | `true` |
| `crawler.advisories.httpsProxy` | Proxy for advisory calls, such as `http://proxy.example.com:3128`. The pod's `HTTPS_PROXY` isn't used | `""` |
| `crawler.advisories.httpsProxySecretRef` | Secret `name` and `key` for a proxy URL with a password. Wins over `httpsProxy` | unset |
| `crawler.advisories.caSecretRef` | Secret `name` and `key` holding the PEM CA for a proxy that re-signs TLS | unset |

Each service block (`api`, `web`, `worker`, `crawler`, `forge`) accepts `image`, `resources`, `autoscaling`, `annotations`, and its probes; all but `web` also take `logLevel`. Replica counts live in one place, `replicaCount.<service>`.

`<service>.env` is not a free-form list: the chart reads only the keys shown in [`values.yaml`](values.yaml) and ignores anything else. To set another environment variable on the backend services, add it to the `shoehorn-backend-overrides` ConfigMap. The api, worker, crawler and forge pods load it after the chart's own ConfigMap, and it survives upgrades and `helm uninstall`. Restart the pods to pick up a change.

The chart fails template rendering when a required `*SecretRef` can't resolve to a Secret name, or when an auth provider is missing required fields. Errors surface as plain messages in `helm install` output.

### Identity providers

Supported: Zitadel (default), Okta, Microsoft Entra ID, and Keycloak. Set `auth.provider` and fill in the matching `auth.<provider>` block:

| Provider | `auth.provider` | Example values | Setup guide |
|---|---|---|---|
| Zitadel | `zitadel` | [`values-minimal.yaml`](examples/values-minimal.yaml) | |
| Okta | `okta` | [`values-okta.yaml`](examples/values-okta.yaml) | [Okta](https://docs.shoehorn.dev/integrations/okta) |
| Microsoft Entra ID | `entra-id` | [`values-entraid.yaml`](examples/values-entraid.yaml) | [Entra ID](https://docs.shoehorn.dev/integrations/entra-id) |
| Keycloak | `keycloak` | [`values-keycloak.yaml`](examples/values-keycloak.yaml) | [Keycloak](https://docs.shoehorn.dev/integrations/keycloak) |

Keycloak doesn't put the client ID in a token's audience by default, so `auth.audience` is required there.

### First login

Every login goes through your IdP via OIDC. There's no local-user or port-forward fallback. A new install starts with no roles assigned, so set a bootstrap admin before the first login:

| Parameter | Description | Default |
|---|---|---|
| `rbac.roleAssignment.tenantAdmin.user` | Email of the account that gets `tenant:admin` on its first login, only while no roles exist yet. Keep it set: it's how this admin gets back into their account after an identity provider switch, and nothing from the old provider is removed until they've signed in through the new one | `""` |
| `rbac.roleAssignment.tenantAdmin.group` | IdP group whose members get `tenant:admin` on first login instead. If both are set, `user` wins. A group doesn't get anyone back in after a provider switch, and with only a group set, the old provider's accounts aren't removed | `""` |

Without one of these set, no one can reach `/admin/directory/roles` to grant access after install. `helm install`/`helm upgrade` prints the resolved bootstrap account (or a warning if neither is set) in its NOTES. After the first login, manage roles at `https://<global.domain>/admin/directory/roles`.

### MCP (Model Context Protocol)

MCP OAuth lets MCP clients sign in to `/mcp` with an OIDC bearer token from your IdP, alongside personal access tokens, which keep working either way. With `auth.mcp.enabled=auto` (the default), it turns on when the audience and the public MCP URL can be worked out. If they can't, the API logs a warning and falls back to personal access tokens only instead of refusing to start. Set it to `true` once you depend on OAuth: the warning becomes a startup error.

| Parameter | Description | Default |
|---|---|---|
| `auth.mcp.enabled` | `auto`, `true` or `false` (see above) | `auto` |
| `auth.mcp.audience` | Expected audience for MCP bearer tokens; empty works it out from the active provider (Keycloak: the MCP URL, which an Audience mapper must put in the token) | `""` |
| `auth.mcp.clientId` | OAuth app an admin registered in the IdP for MCP clients to authenticate as. Required before the MCP setup page can offer company login: no supported IdP lets a client self-register | `""` |
| `auth.mcp.callbackPort` | Loopback port the MCP client listens on for the sign-in redirect; must match the IdP's registered redirect URI, port included | `8080` |
| `mcp.resourceUrl` | Canonical MCP endpoint advertised in the RFC 9728 Protected Resource Metadata document; empty derives `https://<global.domain>/mcp` | `""` |

Set `auth.mcp.enabled=false` to opt out and keep MCP clients on personal access tokens only.

## Upgrading

```bash
helm upgrade shoehorn oci://ghcr.io/shoehorn-dev/helm-charts/shoehorn \
  --namespace shoehorn --values custom-values.yaml --wait

helm history shoehorn -n shoehorn
helm rollback shoehorn 1 -n shoehorn
```

### PostgreSQL is decoupled from chart upgrades

The postgres StatefulSet uses `updateStrategy: OnDelete`. Chart upgrades don't restart the database pod, so platform releases don't block on postgres rolling. Roll it explicitly when bumping the postgres image:

```bash
kubectl delete pod -n shoehorn shoehorn-postgresql-0
```

The postgres image tag is pinned in `values.yaml` and tracks postgres releases, not platform releases.

### Switching Redpanda to persistent storage recreates the StatefulSet

`volumeClaimTemplates` is immutable on a StatefulSet. If a release runs Redpanda with `redpanda.persistence.enabled: false` (data on an `emptyDir`) and you switch it to `true`, `helm upgrade` fails: the API server rejects adding a volume claim to the existing StatefulSet.

Delete the StatefulSet first, then upgrade. The `emptyDir` holds only in-flight events, so this loses nothing a normal pod restart wouldn't:

```bash
kubectl delete statefulset shoehorn-redpanda -n shoehorn
helm upgrade shoehorn ... --values custom-values.yaml --wait
```

Redpanda comes back on a PVC and keeps its data across restarts. Producers (api, worker, crawler, forge) get connection errors during the recreate and reconnect once it is ready.

### Changing a data volume size

`postgresql.persistence.size`, `meilisearch.persistence.size`, `valkey.persistence.size`, and `redpanda.persistence.size` hit the same `volumeClaimTemplates` immutability as above: on an existing release, `helm upgrade` fails if the new value differs from what's already deployed, because the chart renders it straight into `volumeClaimTemplates`. The chart checks this at render time (via `lookup`, so it only fires against a live cluster, never on an offline `helm template`) and fails with a message naming the component and the old and new size, instead of the apiserver's generic `StatefulSet.apps "..." is invalid` error.

**Growing** a volume:

1. Confirm the StorageClass supports it: `kubectl get storageclass <name> -o jsonpath='{.allowVolumeExpansion}'` should print `true`.
2. Patch the PVC directly - the StatefulSet's `volumeClaimTemplates` only drives the initial PVC creation, not resizes:
   ```bash
   kubectl patch pvc data-shoehorn-valkey-0 -n shoehorn -p '{"spec":{"resources":{"requests":{"storage":"20Gi"}}}}'
   ```
3. Recreate the StatefulSet so the chart's declared size matches reality. The existing PVC is reused as-is - this step doesn't touch the data, it just stops the next unrelated upgrade from hitting the same immutability error:
   ```bash
   kubectl delete statefulset shoehorn-valkey -n shoehorn
   helm upgrade shoehorn ... --values custom-values.yaml --wait
   ```

**Shrinking** isn't supported by Kubernetes PVC resize at all, with or without this chart - growing is the only direction the API accepts. Shrinking means destroying the PVC and letting a new, smaller one get provisioned, which loses everything on it. Back up first (see Upgrading Meilisearch below for the Meilisearch case), then:
```bash
kubectl delete statefulset shoehorn-valkey -n shoehorn
kubectl delete pvc data-shoehorn-valkey-0 -n shoehorn
helm upgrade shoehorn ... --values custom-values.yaml --wait
```

### Upgrading Meilisearch

Meilisearch won't start when its data directory was written by an older version. Boot a v1.53 image on a v1.45 volume and the pod crashloops with a "database version is incompatible" error until the data is migrated. The chart moves the default `meilisearch.image.tag` with platform releases: expect this whenever a release changes the version.

`meilisearch.upgradeOnStart` is on by default and does the migration in place on the existing PVC, the first time the new version boots. Later restarts are a no-op. It rewrites the data directory and there is no automatic rollback. Back up before any upgrade that moves the version.

**1. Back up.** Trigger a Meilisearch snapshot, and snapshot the PVC if your storage supports it. The StatefulSet's PVC is `data-<release>-meilisearch-0` (for release `shoehorn`, `data-shoehorn-meilisearch-0`).

```bash
# Meilisearch-level snapshot (writes into /meili_data/snapshots on the PVC)
kubectl -n shoehorn port-forward svc/shoehorn-meilisearch 7700:7700 &
curl -X POST http://127.0.0.1:7700/snapshots -H "Authorization: Bearer $MEILI_MASTER_KEY"
# Poll the returned taskUid until status is "succeeded"
curl "http://127.0.0.1:7700/tasks/<taskUid>" -H "Authorization: Bearer $MEILI_MASTER_KEY"
```

```yaml
# Volume-level snapshot (needs a CSI driver with VolumeSnapshot support)
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshot
metadata:
  name: meilisearch-pre-upgrade
  namespace: shoehorn
spec:
  volumeSnapshotClassName: <your-snapshot-class>
  source:
    persistentVolumeClaimName: data-shoehorn-meilisearch-0
```

**2. Raise the startup budget, then upgrade.** A large index takes a while to migrate. The default budget is about 150s (`failureThreshold` 30 x `periodSeconds` 5), and the probe kills the pod mid-migration if the conversion runs past it.

```yaml
meilisearch:
  startupProbe:
    httpGet: { path: /health, port: 7700 }
    initialDelaySeconds: 10
    periodSeconds: 5
    failureThreshold: 180   # about 15 min, put it back afterwards
    timeoutSeconds: 3
```

```bash
helm upgrade shoehorn oci://ghcr.io/shoehorn-dev/helm-charts/shoehorn   --namespace shoehorn --values custom-values.yaml --wait
```

**3. Watch it finish.**

```bash
kubectl -n shoehorn logs -f shoehorn-meilisearch-0          # migration log lines
kubectl -n shoehorn get pod shoehorn-meilisearch-0 -w        # wait for Running + Ready
curl http://127.0.0.1:7700/version -H "Authorization: Bearer $MEILI_MASTER_KEY"  # confirm the version
```

Then run a search in the app and confirm results come back.

**4. Put the startup budget back.** Drop the `startupProbe` override and upgrade again. Leave `upgradeOnStart` on. It has nothing to do until the next version bump.

**Rollback.** Downgrading the image won't undo the migration, because the migrated data directory can't be opened by the old engine. Roll the release back and restore the PVC from the snapshot. If the migration is still running, cancelling its `upgradeDatabase` task rolls the database back.

```bash
helm rollback shoehorn <previous-revision> -n shoehorn
```

**Recovering without a snapshot.** Meilisearch holds nothing Shoehorn can't rebuild. Start the pod on an empty PVC and rebuild the indexes from Postgres:

```bash
curl -X POST https://<your-domain>/api/v1/admin/backfill -H "Authorization: Bearer <admin-token>"
curl https://<your-domain>/api/v1/admin/backfill/status -H "Authorization: Bearer <admin-token>"
```

Document content comes from your repositories rather than Postgres, so it needs a recrawl too:

```bash
curl -X POST https://<your-domain>/api/v1/admin/recrawl -H "Authorization: Bearer <admin-token>"
```

**Migrating by hand.** Set `meilisearch.upgradeOnStart: false` and pass the flag yourself through `meilisearch.extraArgs`. Meilisearch renamed it in v1.51: `--experimental-dumpless-upgrade` up to v1.50, `--upgrade-db` from v1.51. An engine acts on its own name and ignores the other. Match the flag to your image tag.

```yaml
meilisearch:
  upgradeOnStart: false
  extraArgs:
    - --upgrade-db
```

## Operational notes

### Pod security per service

`podSecurityContext` and `securityContext` apply to the api, worker, crawler and forge pods. Each of those services also takes its own `podSecurityContext`, `securityContext` and `automountServiceAccountToken`. Keys you set on a service win over the chart-wide ones:

```yaml
worker:
  automountServiceAccountToken: false
  securityContext:
    readOnlyRootFilesystem: true
```

The API runs addon code. Its containers get a read-only root filesystem, and its pod gets no Kubernetes API token. The API uses neither. A chart-wide `readOnlyRootFilesystem: false` doesn't change the API; set `api.securityContext.readOnlyRootFilesystem` for that.

If a sidecar in the API pod reads the token, set `api.automountServiceAccountToken: true`. The Vault Agent injector does, and it refuses a pod without one. Linkerd's default setup mounts its own token and needs no change.

### Addons

Needs Shoehorn v0.8.0.

Set `addons.enabled: false` to run Shoehorn without addon code. Installed addons keep their config, secrets and entities, and start again when you set it back to `true`. Publishing and installing addons is refused in the meantime.

Addons can't call private addresses. To let them reach a self-hosted tool, name its host:

```yaml
addons:
  privateHosts:
    - gitlab.corp.example
    - "*.tools.corp.example"
```

The addon's manifest has to list the host too, and calls are HTTPS only. If the host's certificate comes from your own CA, mount the CA file into `/etc/ssl/certs` with `extraVolumes` and `extraVolumeMounts`. Loopback, link-local and cloud metadata addresses stay blocked.

If your cluster reaches the internet only through a proxy, set it for addons:

```yaml
addons:
  httpsProxy: http://proxy.example.com:3128
```

The proxy looks up the names addons call, so set it to refuse private, loopback and cloud metadata addresses. Shoehorn refuses them only when the cluster can look the name up too. Calls to `privateHosts` don't go through the proxy.

### Addons and API replicas

From Shoehorn v0.8.0, addons work with any `replicaCount.api` and with `api.autoscaling`. On an older Shoehorn, keep one API replica if you use addons: there, a change to an addon reaches only the pod that got the request.

### cert-manager bundling is unsupported

`certManager.install: true` exists in `values.yaml` but doesn't work reliably: Helm validates the chart's `Certificate` and `ClusterIssuer` manifests against the API server before applying them, and cert-manager CRDs from the same release aren't registered yet at validation time.

Install cert-manager out-of-band, then deploy this chart with `certManager.install: false`:

```bash
helm install cert-manager jetstack/cert-manager \
  --namespace cert-manager --create-namespace \
  --version v1.20.5 --set crds.enabled=true --wait
```

### Use a namespaced `Issuer` on small clusters

`certManager.issuer.kind: ClusterIssuer` (the default) looks for the CA secret in cert-manager's `clusterResourceNamespace` (default `cert-manager`), not the release namespace. The chart creates the CA secret in the release namespace, so the issuer fails with `secrets "shoehorn-ca-secret" not found`.

Either configure cert-manager with `--cluster-resource-namespace=<release-ns>`, or switch this chart to a namespaced Issuer:

```yaml
certManager:
  issuer:
    kind: Issuer
global:
  mtls:
    issuerKind: Issuer
postgresql:
  tls:
    issuerKind: Issuer   # only when postgresql.tls.enabled
meilisearch:
  tls:
    issuerKind: Issuer   # only when meilisearch.tls.enabled
```

### The bundled Redpanda is a single broker

Keep `redpanda.replicas` at `1`; the chart refuses to render with more. The bundled StatefulSet has no cluster configuration, so extra replicas would not join the first one: each would start as its own separate one-broker cluster. For a replicated, multi-broker setup, run Redpanda or Kafka outside the chart and point the services at it with `redpanda.external.enabled` and `redpanda.external.brokers` (see [`examples/values-external-db.yaml`](examples/values-external-db.yaml)).

### Redpanda production mode and persistence

`redpanda.developerMode` defaults to `false`, so Redpanda runs with fsync durability and the production checks on. Keep `redpanda.persistence.enabled: true` (the default) so queued events survive pod restarts.

Set `redpanda.developerMode: true` only for throwaway local or CI installs where losing queued events on restart is fine. The setting takes effect when the Redpanda pod next restarts.

`redpanda.topicPartitions` and `redpanda.replicationFactor` (both default `1`) apply to the topics the worker creates on startup. Leave them at `1` on the bundled broker. Raise them only against an external multi-broker cluster. Partition count applies to new topics only: existing topics keep theirs until recreated.

`redpanda.topicRetentionMs`, `topicRetentionBytes`, `topicSegmentBytes`, and `topicSegmentMs` cap how much Redpanda keeps on disk. Defaults hold roughly a day per topic with a 128 MiB-per-partition ceiling. The worker applies these to existing topics on startup, so changing them takes effect on the next worker restart without recreating topics. Tune retention down for tighter installs or up for longer replay/compliance windows.

### Securing Redpanda

Events briefly carry user records (names, emails) through Redpanda on the way to the search index, and with persistence on, that data sits on the Redpanda PVC for the retention window. Two things worth setting in production:

- **Encrypted storage.** Point `redpanda.persistence.storageClass` at a storage class that encrypts at rest.

- **Network policy.** The Kafka API has no authentication or TLS (the chart refuses `redpanda.tls.enabled`, because the services only speak plaintext to the bundled broker), so any pod that can reach it can read or write topics. Set `redpanda.networkPolicy.enabled: true` to restrict ingress to pods in the release namespace. It needs a CNI that enforces NetworkPolicy (Cilium, Calico, etc.); on clusters without one it's a harmless no-op.

### Real client IPs need `global.trustedProxies`

The API runs behind your ingress controller, so every request reaches it with the proxy's IP as the source. To recover the real client IP it reads the `X-Forwarded-For` and `X-Forwarded-Proto` headers, but only from sources listed in `global.trustedProxies`. Without that allowlist a client could spoof those headers.

Leave it empty and the API uses the proxy's IP as the client IP. Rate limiting then buckets every caller together, and request logs and audit records all show the proxy instead of the caller. Login and authorization still work; only IP attribution is affected.

Set it to the range your ingress traffic comes from. For Traefik or another in-cluster ingress controller, that's the pod network CIDR:

```yaml
global:
  trustedProxies: "10.0.0.0/8,172.16.0.0/12,192.168.0.0/16"
```

Malformed entries and catch-all ranges (`0.0.0.0/0`, `::/0`) are dropped at startup, with a warning in the API log. A catch-all would trust every source and defeat the check.

## Troubleshooting

```bash
# Pod state and logs
kubectl get pods -n shoehorn
kubectl logs -n shoehorn <pod-name>
kubectl describe pod -n shoehorn <pod-name>

# Secret keys
kubectl get secret shoehorn-credentials -n shoehorn -o jsonpath='{.data}' | jq 'keys'

# Database
kubectl logs -n shoehorn -l app.kubernetes.io/component=postgresql

# Ingress
kubectl get ingressroute -n shoehorn   # Traefik
kubectl get ingress -n shoehorn        # standard
```

## Support

- Documentation: <https://docs.shoehorn.dev>
- Source: <https://github.com/shoehorn-dev/helm-charts>
- Issues: <https://github.com/shoehorn-dev/helm-charts/issues>

## License

Apache-2.0
