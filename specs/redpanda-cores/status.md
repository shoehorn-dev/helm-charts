# Bundled Redpanda on machines with many cores: status

Last updated: 2027-01-01

Branch `fix/redpanda-cores`, worktree `helm-charts-worktrees/redpanda-cores`, from `main`
at 9cf46f3. Docs: branch `docs/redpanda-cores`, from 242a47e. Both pushed with
a PR on 2027-01-01.

| Task | State |
|---|---|
| T1 to T3 | done |
| T4 | done: all nine reviewers, chart tests and lint on the final files |

## Live, 2027-01-01

k3s v1.33.4, the Redpanda part of the chart with its default resources. Cores are the
node's.

| What | Cores | Result |
|---|---|---|
| The released chart | 8 | runs, 8 threads |
| Upgraded to this branch: 3 topics with 500 messages each, one with 12 partitions | 8 | runs, 2 threads, every message there, the reader's position too |
| The same pod on more cores | 32 | runs, 2 threads, messages there |
| This branch, new install | 32 | runs, 2 threads |
| The released chart, new install | 32 | `CrashLoopBackOff`, `Failed to allocate 4325376 bytes` |
| This branch, CPU limit 14, memory limit 4 GiB | 8 | runs, 14 threads with 178 MiB each |
| The same, CPU limit 15 | 8 | runs, 15 threads with 166 MiB each |
| The same, CPU limit 16 | 8 | doesn't start: `Memory: '154.000MiB' below required: '161.880MiB'` |
| This branch, memory limit 2 GiB, CPU limit 2 | 4 | runs, 2 threads |
| The same, CPU limits 3 and 4 | 4 | don't start: 158 and 118 MiB for each thread |
| The released chart, memory limit 2 GiB as in `examples/values-production.yaml` | 2 | runs, 2 threads |
| The same | 3 and 4 | doesn't start: `Memory: '158.000MiB' below required: '162.760MiB'` on 3 |

The issue speaks of 16 cores. With our production example it's 3.

## Checks

- Chart tests: 227 pass. The three new ones fail without the change.
- `helm lint`: clean.

## Reviews

Nine reviewers on another model, one at a time, together with #1345.

| ID | Severity | Before this change? | Finding | Outcome |
|---|---|---|---|---|
| CR-5 | Nit | no | A CPU limit of 16 or more with the default 4 GiB can stop a broker that runs today on a smaller node | fixed: `values.yaml` says what the limit does and how far 4 GiB goes |
| CR-6 | Question | no | Does it start with more threads than the node has cores? | yes: 2 threads on one core, 15 on eight |
| CM-1 | Nit | no | The note on memory speaks of 4 GiB, and the production example has 2 | measured, and both files say it now |
| CM-2 | Nit | no | "16 or more cores" is only true with the default memory | fixed in `Chart.yaml` and the changelog |

Reviewers 2 to 5 and 7 to 9 (security, error handling, concurrency, API design, logging,
performance, tests) had no findings here.
