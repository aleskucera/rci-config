# RCI cluster reference

Hardware, limits and storage, from the RCI wiki and SLURM (December 2026). For what
is free right now use `rci avail`.

## Nodes

| Nodes | Partitions | GPUs per node | SLURM CPUs (threads) | RAM | CPU |
|---|---|---|---|---|---|
| n01-n20 | `cpu*` | - | 46 | 384 GB | Intel Xeon Gold 6146 |
| n33 | `smp`, `cpu*` except `cpuextralong` | - | 382 | 1.5 TB | Intel Xeon Platinum 8160 |
| n21-n32 | `gpu*` | 4x V100 32 GB | 70 | 384 GB | Intel Xeon Gold 6150 |
| a01-a16 | `amd`, `amdfast`, `amdlong`, `amdextralong` | - | 126 | 1 TB | AMD EPYC 7543 |
| g01-g10 | `amdgpu*` | 4x A100 40 GB | 124 | 1 TB | AMD EPYC 7543 |
| g11-g12 | `amdgpu*` | 8x A100 40 GB | 252 | 1 TB | AMD EPYC 7763 |
| h01-h03 | `h200*` | 8x H200 141 GB | 124 | 2.3 TB | AMD EPYC 9355 |
| ipu01 | `ipu` | Graphcore M2000 | 126 | 1 TB | AMD EPYC 7543 |

GPUs within a node are connected by NVLink. An even share of a node per GPU is about
17 CPUs / 90 GB (V100), 31 CPUs / 250 GB (A100; 125 GB on g11-g12) and
15 CPUs / 280 GB (H200). Asking for more can leave GPUs unusable for others.

All nodes can reach the internet, but cannot be reached from it.

## Login nodes

No GPUs, and nothing heavy may run there. If something must run on one, use `login4`
(newest CPUs, most RAM). Native code built on `login` matches the `n*` nodes, on
`login3` the `a*`/`g*` nodes, on `login4` the `h*` nodes.

## Limits

Per user, over all running jobs (QoS `collaborator`): 6 GPUs, 800 CPUs, 6 TB RAM, and
at most 500 submitted jobs. The non-`fast` partitions add lower CPU/RAM caps, e.g. 200 CPUs
and 3 TB on `cpu` and `gpu`. Arrays: highest index 1000. Current values:
`rci -- sacctmgr -nP show qos format=name,maxtrespu,maxjobspu,maxsubmitpu`.
A job over a limit stays PENDING with a `QOSMax...` reason until other jobs end.

## Storage

| Path | Use | Quota | Speed | Visible from |
|---|---|---|---|---|
| `/home` | code, small files | 2.5 TB | medium | all nodes |
| `/mnt/personal/$USER` | own active data, checkpoints, outputs | 10 TB | very fast | all nodes |
| `/mnt/data` | shared project and group data | 10 TB | very fast | all nodes |
| `/mnt/archive` | archived data | 100 TB | very slow | login nodes only |
| `/data/temporary` | scratch on the node's own SSD | 100 GB | fast | that node only |

Scratch is not reliably cleaned after a job, so delete what you create:

```bash
scratch=$(mktemp -d "/data/temporary/$USER-$SLURM_JOB_ID-XXXXXX")
trap 'rm -rf -- "${scratch:?}"' EXIT
```
