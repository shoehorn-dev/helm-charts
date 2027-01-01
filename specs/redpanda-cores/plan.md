# Bundled Redpanda on machines with many cores: plan

Issue: shoehorn-dev/shoehorn-platform#1346. Facts: `research-2027-01-01-cores.md`.

## Problem

Redpanda starts one thread for every core of the node and splits its memory between
them. The chart gives it 4 GiB and a CPU limit of 2, and doesn't say how many threads
to start. From about 16 cores there isn't enough memory for each, and it crashes at
start with the default values.
With the 2 GiB in `examples/values-production.yaml` that happens from 3 cores.

## Goal

The bundled Redpanda starts with the default values on any node, an existing install
keeps its topics and messages, and there is nothing new to set.

## Approaches

1. **`--smp` from the container's own CPU limit (chosen).** Kubernetes fills the limit
   in, in whole cores and rounded up, so `redpanda.resources.limits.cpu` stays the one
   setting. Without a limit Kubernetes would fill in the node's cores, so then it's 2.
2. A fixed `--smp=2`. Somebody who raises the CPU limit would get nothing for it.
3. A new value, `redpanda.smp`. One more thing to find, and to keep equal to the limit.
4. More memory by default. Every install pays for it, and the next bigger node breaks again.

## Tasks

- [x] T1 The arguments and `CPU_LIMIT`, test first (`tests/redpanda_cores_test.yaml`).
- [x] T2 Live on k3s: an upgrade from the released chart with messages in place, and a
      start on 32 cores.
- [x] T3 Release note in `Chart.yaml`, one changelog line in the docs.
- [x] T4 Nine reviewers on another model, findings triaged, validation.

## Other surfaces

None. The platform's Docker Compose file has passed `--smp 2` all along. The Terraform
module installs this chart.
