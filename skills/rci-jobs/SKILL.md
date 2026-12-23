---
name: rci-jobs
description: Submit, wait for and read SLURM jobs on the RCI cluster (CTU, login3.rci.cvut.cz) from any machine - laptop, dgx07, dasenka or RCI itself. Use whenever a task needs a GPU/CPU job on RCI, sbatch, squeue, scancel, sacct, job logs, or results of a cluster run.
---

# RCI jobs

Always go through the `rci` command (on PATH; also next to this file). It behaves
the same on every machine: on the RCI login node it calls SLURM directly, anywhere
else it runs over ssh on the login node. Do not call `sbatch` yourself, and never
`ssh` into compute nodes to start work.

```bash
rci submit [sbatch options] slurm/train.batch [script args]   # stdout: the job id
rci wait JOBID [JOBID...]     # blocks until all end; exit 0 only if all COMPLETED
rci status [JOBID...]         # state, time, exit code, peak memory, node/reason
rci avail                     # free GPUs/CPUs/memory and partition time limits
rci logs JOBID [N]            # last N lines (default 100); array task: JOBID_TASK
rci -- scancel JOBID          # any other command on the login node
```

Use `rci status` and `rci avail` instead of hand-written `squeue`/`sacct`/`sinfo`:
their output is compact. Without job ids, `status` shows your active jobs and those
that ended in the last day. Do not run `job-history` or `rci_load`: their tables are
made for people and can be very long.

## What `submit` does (and why the rules below exist)

1. Snapshots the **current git working tree** - committed, uncommitted and new
   untracked files, minus git-ignored ones - as a commit, without touching the
   index, branch or files. Submodules are taken at their checked-out commit;
   uncommitted changes *inside* a submodule are not included (it warns).
2. Extracts that snapshot to `~/.rci/runs/<id>/` on RCI and submits from there.
   The job therefore runs exactly the code you had at submit time: later edits,
   branch switches or other agents cannot change it.
3. Symlinks every git-ignored path of the RCI checkout (`.venv`, `.env`,
   `checkpoints/`, `logs/`, `results/`, `slurm/out/`, ...) into the snapshot.
4. Queues a tiny `rci-cleanup` job (afterany) that deletes the snapshot when the
   job ends, however it ends. Files the job wrote into non-ignored paths are first
   copied back to the checkout (never overwriting; a clash becomes
   `<file>.rci-<jobid>`).

Which checkout is the "RCI checkout":
- On RCI or dgx07 (shared `/home`): the git repo you are in.
- On the laptop, dasenka or elsewhere: `~/projects/<repo name>` on RCI (override
  with `RCI_PROJECT=<path under ~>`). The snapshot is pushed there as a hidden
  ref and removed right after; that checkout's files are not modified. It must
  already exist on RCI with its `.venv` etc. set up.

## Rules for batch scripts

- Submit from the **project root**; paths in `#SBATCH --output` and in the script
  are relative to the directory you ran `rci submit` from (`$SLURM_SUBMIT_DIR`).
- Never `cd` to a hard-coded project path (`cd ~/projects/X`, or
  `${X_ROOT:-/home/...}`) - that escapes the snapshot and runs live code. Use
  relative paths or `$SLURM_SUBMIT_DIR`. Do not pass `$PWD` from your shell in
  `--export`: on another machine it is a local path.
- Write outputs (checkpoints, logs, results) into **git-ignored** directories that
  already exist in the RCI checkout, so they land there directly. Create the
  directory there first if needed: `rci -- mkdir -p projects/X/results/run1`.
- Logs: `#SBATCH --output=slurm/out/%x_%j.out` (with `slurm/out/` ignored and
  present). SLURM does not create missing log directories.
- In the job, `$RCI_SNAPSHOT` is the snapshot root, `$RCI_COMMIT` the snapshot
  commit and `$RCI_SRC` the checkout path. There is no `.git` in the snapshot:
  log `$RCI_COMMIT`, not `git rev-parse HEAD`, and record it next to results.
- `--wrap '...'` runs under `/bin/sh`: write `. ./.env`, not `source .env`
  (sh looks only in PATH), or wrap in `bash -c`.
- Pass per-run settings as `--export=ALL,SEED=1` or as script arguments.
- Arrays and dependencies work as usual: `rci submit --array=0-4 ...`,
  `rci submit --dependency=afterok:123 ...`. Every submit is its own snapshot.

## Waiting

Do not poll `squeue` in a loop. Run `rci wait JOBID` as a background command
(it checks `sacct` every 60 s, `RCI_POLL` to change) and continue when it exits;
then read `rci logs JOBID` and the outputs. Exit status 0 means COMPLETED;
otherwise the printed table shows FAILED / TIMEOUT / OUT_OF_MEMORY / CANCELLED,
followed by the last 20 log lines of up to 3 failed jobs. An unknown job id is an error,
and so is a job whose dependency can never be satisfied: `wait` exits at once and
leaves it pending, so `rci -- scancel` it.

## Getting results to a machine without the shared home

```bash
rsync -a rci:projects/X/results/run1/ results/run1/    # or login3.rci.cvut.cz:...
```

## Cluster facts

- Partitions (`rci avail` for live state): `cpufast`/`gpufast`/`amdfast`/
  `amdgpufast`/`h200fast` max 4 h; `cpu`/`gpu`/`amd`/`amdgpu`/`h200` 1 day;
  `*long` 3 days; `*extralong` 21-42 days. Short jobs start sooner: request
  the smallest time that fits.
- Always pass `--time` and `--mem`: no partition sets a default for either.
- Pick the smallest GPU that is enough; do not put a job on H200 that fits an A100:
  - V100 32 GB (`gpu*`): quick tests and supporting jobs. Often the easiest to get, but
    lacks newer features such as native bf16.
  - A100 40 GB (`amdgpu*`): tests, short jobs and longer trainings.
  - H200 141 GB (`h200*`): long or multi-GPU trainings that need the memory or speed.
- GPUs: `--gpus-per-node=N`, on H200 `--gres=gpu:nvidia_h200_nvl:N`. GPU partitions
  reject plain `--gpus=N`. At most 6 GPUs per user across all running jobs.
- Code compiled for the host CPU on Intel nodes (`n*`) does not run on AMD nodes
  (`a*`, `g*`, `h*`): build it on the kind of node that will run it.
- Python environments: use `uv`. Modules (`ml`) also exist, but need a login shell:
  start the batch script with `#!/bin/bash -l`.
- Put datasets, checkpoints and large outputs in `/mnt/personal/$USER`, not `/home`.
- If jobs fail only on one node or GPU, suspect the hardware: resubmit with
  `--exclude=NODE` and tell the user, who can mail the admins.
- Node specs, CPU/RAM per GPU, user limits, storage quotas and local scratch:
  [CLUSTER.md](CLUSTER.md). Read it when sizing a job or choosing where data goes.
- `rci logs` resolves logs even after the snapshot is gone. For jobs not
  submitted with `rci`, it only works while SLURM still remembers the job.
