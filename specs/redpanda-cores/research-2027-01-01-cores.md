# Redpanda and the number of cores, 2027-01-01

Measured with redpandadata/redpanda:v26.2.8 on a machine with 32 cores, 4 GiB and a CPU
limit of 2 for the container.

| Claim | Verdict | How |
|---|---|---|
| The image starts `redpanda start --overprovisioned` when no arguments are given | verified | `docker inspect`: entrypoint `/entrypoint.sh`, command `redpanda start --overprovisioned` |
| It starts one thread per core of the node, whatever the CPU limit | verified | 32 threads with `--cpus 2` on 32 cores |
| A store written with 8 threads opens with 2 | verified | four topics, one with 12 partitions, 500 messages each, all there. So were the read positions. Back to 8 works too |
| `--smp=2` on one core doesn't start | refuted | it starts, with 2 threads |
| 4 GiB is enough for 15 threads and not for 16 | verified | the chart's StatefulSet on k3s, 8 cores, CPU limits 14, 15 and 16. Redpanda keeps about 1.5 GiB for the system and wants 161.88 MiB for each thread |
| 2 GiB is enough for 2 threads and not for 3 | verified | the same on 4 cores. The released chart with 2 GiB runs on 2 cores and not on 3 or 4 |
| Fewer cores are supported in an existing cluster since 24.3, and not before | verified in the docs, not tried on older versions | [Manage Pod Resources, 24.2](https://docs.redpanda.com/streaming/24.2/manage/kubernetes/k-manage-resources/), [Helm spec, 25.3](https://docs.redpanda.com/streaming/25.3/reference/k-redpanda-helm-spec/) |

Every chart that was tagged, from 0.3.0 on, installs Redpanda 26.1.6 or later, so no
existing install comes from a version that refuses fewer cores.
