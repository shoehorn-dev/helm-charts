# Releasing a chart

A release publishes a chart exactly as it is on `main`. `Chart.yaml` is the
source of truth for the chart version, the app version and the changelog. The
release workflow reads them and rewrites nothing.

The two charts release separately, each with its own version.

## Steps

1. **Prepare `Chart.yaml`** in a pull request:
   - `version`: the new chart version. Every release needs a new one.
   - `appVersion`: the image version the chart installs by default
     (`v<appVersion>`). It does not have to match `version`: a chart can be
     released on its own, ahead of or behind the images. Keep it in quotes.
   - `artifacthub.io/changes`: what this release changes. See below.
2. **Merge** the pull request to `main`.
3. **Run the Release workflow** (Actions, Release, Run workflow) on `main` and
   pick the chart. Or: `gh workflow run release.yaml -f chart=shoehorn`.

The workflow then runs the CI checks on that commit, pushes the chart to
`oci://ghcr.io/shoehorn-dev/helm-charts/<chart>`, signs it, and creates the
tag `<chart>-v<version>` and the GitHub release.

## What the workflow refuses

| Refusal | Fix |
|---------|-----|
| Not run from `main` | Merge first. |
| A CI check fails (lint, template, unit tests, schema, examples) | Fix it on `main`. |
| The tag or the registry already has this version | Set a new `version`. A published version is never replaced. |
| A default image `shoehorned/shoehorn-<service>:v<appVersion>` is not published | Publish the images, or set `appVersion` to a published version. |
| The changelog does not parse, has an unknown `kind`, an empty or repeated entry | Fix the block. |
| The changelog still has an entry from the previous release | Replace the block with this release's changes. |

Nothing is pushed before all of these pass.

## The changelog block

`artifacthub.io/changes` in `Chart.yaml` is published as written, to Artifact
Hub and as the GitHub release notes. It describes one release.

- After a release, the first pull request that changes the chart replaces the
  whole block. Later pull requests add their entries to it.
- `kind` is one of `added`, `changed`, `deprecated`, `removed`, `fixed`,
  `security`.
- Put each `description` in double quotes. Unquoted text with a colon or a
  `#` is not a string to YAML, and Artifact Hub then rejects the version.
- Write for the person upgrading: what was wrong or what is new, and what
  they have to change. Start breaking changes with "Breaking:".

```yaml
  artifacthub.io/changes: |
    - kind: fixed
      description: "With ingress.enabled and no ingress.hosts, the chart rendered an Ingress with no rules. It now routes global.domain."
    - kind: changed
      description: "Breaking: the chart now refuses redpanda.replicas above 1. Set it back to 1, or use redpanda.external."
```

Check it locally (needs Python with PyYAML):

```bash
python .github/scripts/release_tool.py check shoehorn
python .github/scripts/release_tool.py notes shoehorn   # preview the release notes
```

CI runs the same check on every pull request.

## Artifact Hub

Artifact Hub reads the registry on its own schedule, so a release shows up
there after a delay. `artifacthub-repo.yml` in each chart directory (owners,
ignored versions) is published with every release; to publish a change to it
without releasing, run the "Publish Artifact Hub metadata" workflow.

## If a release went wrong

A published version is not replaced. Fix the problem on `main`, set the next
patch `version`, and release that. If a bad version should disappear from
Artifact Hub, add it to `ignore` in the chart's `artifacthub-repo.yml`.
