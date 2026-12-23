# RCI Cluster Configuration

A collection of wrapper scripts for the [RCI cluster](https://login.rci.cvut.cz/) at CTU Prague. The cluster uses SLURM; this repo provides short, interactive commands for the common workflows (submitting jobs, opening Jupyter, tunneling, etc.) so you don't have to remember raw `sbatch` / `srun` / `squeue` invocations.

## Example

Instead of the raw SLURM flow:

```bash
$ squeue -u <username>
    JOBID PARTITION     NAME     USER ST       TIME  NODES NODELIST(REASON)
    7261076   gpufast     bash <username>  R       0:14      1 n21
$ scancel 7261076
```

You pick a job interactively:

```bash
$ cancel-job

Jobs for user <username>:
            JOBID PARTITION NAME USER ST TIME NODES NODELIST(REASON)
[1]       7261076   gpufast bash ...

Enter the number of the job to cancel: 1
Job 7261076 has been cancelled.
```

## Repository structure

```
.
├── commands/
│   ├── rci/           # Commands to run on the cluster (login / compute nodes)
│   └── local/         # Commands to run on your own machine
├── envs/
│   └── base.sh        # Default module set (used when a project has no .env / .venv)
├── jobs/              # Jinja2 templates for SLURM batch scripts
├── src/
│   └── create_job_file.py   # Renders the Jinja2 template for run-jupyter
├── configure_rci.sh   # One-time setup on the cluster
└── configure_local.sh # One-time setup on your machine
```

## Setup

### On RCI

Clone into `$HOME` (the path matters — scripts assume `~/rci-config`):

```bash
cd ~
git clone <repo-url> rci-config
bash rci-config/configure_rci.sh
```

This makes the commands executable and adds `~/rci-config/commands/rci` to your `PATH`. Start a new shell (or `source ~/.bashrc`) afterwards.

### Locally

```bash
git clone <repo-url> rci-config
bash rci-config/configure_local.sh
```

Prompts once for your RCI username, exports it as `$RCI_USER`, and adds `commands/local` to your `PATH`.

## Project layout on RCI

Put each project in `~/projects/<name>/`. The scripts look there and auto-detect the environment in this order:

1. `~/projects/<name>/.env` — a shell file that's `source`d (`ml …` calls, `source .venv/bin/activate`, etc.)
2. `~/projects/<name>/.venv/bin/activate` — a Python virtualenv (works with `uv`, `venv`, `virtualenv`)
3. Fallback — prompts for the base modules (`envs/base.sh`) or a Singularity image

Singularity images go in `/mnt/personal/<user>/singularity/<project>.sif`.

## For coding agents: `rci` + the `rci-jobs` skill

The commands below are interactive. Agents (Claude Code, Codex, Gemini CLI) use
`rci` instead: one non-interactive command that works the same on the laptop,
dgx07, dasenka and RCI itself, and a skill that tells agents how to use it.

```bash
bash install_agents.sh     # on each machine: ~/.local/bin/rci + skill symlinks
```

```bash
rci submit [sbatch options] slurm/train.batch [args]   # prints the job id
rci wait JOBID...                                       # exit 0 iff all COMPLETED
rci status [JOBID...]                                   # compact job table
rci avail                                               # free GPUs/CPUs per node group
rci logs JOBID [N]
rci -- scancel JOBID                                    # anything on the login node
```

`rci submit` runs every job from its own snapshot of the git working tree
(uncommitted changes included) under `~/.rci/runs/`, so editing code or batch files
afterwards cannot change a queued or running job. Git-ignored paths (`.venv`,
`checkpoints/`, `slurm/out/`, ...) are symlinked from the checkout, and an
`afterany` cleanup job removes the snapshot when the job ends. From machines
without the RCI home (laptop, dasenka) the snapshot is pushed to
`~/projects/<repo>` on RCI first. Details and batch-script rules:
[`skills/rci-jobs/SKILL.md`](skills/rci-jobs/SKILL.md).

## Commands (on RCI)

| Command | What it does |
|---|---|
| `my-jobs` | Lists your queued / running SLURM jobs. |
| `job-history [days] [filters]` | Shows finished/failed/cancelled jobs (via `sacct`) with state, exit code, elapsed time, requested vs. peak memory, and GPU count. `my-jobs` only shows what's still queued; this is for after the fact. Defaults to the last 14 days. Can filter by partition and/or state - see [Filtering job history](#filtering-job-history). |
| `interactive-job` | Starts an interactive shell on a compute node. Auto-detects `.env` / `.venv` and activates it; picks from live availability; supports `any-gpu` / `any-cpu`. Remembers last settings. |
| `connect-job` | Attaches a shell to an already-running job (`srun --overlap`). |
| `cancel-job` | Cancels one of your jobs. |
| `job-logs` | Finds and `tail -f`'s the log file of a running job. |
| `run-jupyter` | Submits a Jupyter notebook as a SLURM batch job. Prints the SSH tunnel command to run locally. Remembers last settings. |
| `submit-job` | Submits an arbitrary command (e.g. a training script) as a SLURM batch job. Run from inside the project directory - unlike the commands above, it uses `$PWD` rather than `~/projects/<name>`. See [Submitting batch jobs](#submitting-batch-jobs). |
| `rci-load` | Fixed version of the cluster's own `rci_load` usage report. Running as `rci_load` too (via a bashrc function). See [Cluster usage report](#cluster-usage-report). |

### Filtering job history

`job-history` takes a day count plus any of four filters, so the usual triage questions are one
flag away instead of a `grep` down a thousand-row table:

| Flag | Meaning |
|---|---|
| `-p`, `--partition LIST` | show **only** these partitions |
| `--exclude-partition LIST` | **omit** these partitions |
| `-s`, `--state LIST` | show **only** these states |
| `--exclude-state LIST` | **omit** these states |

`LIST` is comma-separated, and each flag may be repeated. Show and omit on the *same* dimension
are mutually exclusive (`--partition` with `--exclude-partition` is an error), but the two
dimensions combine freely.

```bash
job-history 30 -p amdgpu                    # only amdgpu jobs
job-history 7 -s failed,timeout             # only what went wrong
job-history --exclude-state completed       # everything that didn't succeed
job-history 7 -p amdgpu --exclude-state completed
job-history 60 --exclude-partition cpu,cpufast
```

States are matched case-insensitively and accept SLURM's names, its two-letter codes, and a few
aliases - `completed`/`cd`, `failed`/`f`, `cancelled`/`canceled`/`ca`, `running`/`r`,
`pending`/`pd`, `timeout`/`to`, `out_of_memory`/`oom`. Both the one-`l` and two-`l` spellings of
"cancelled" work. A state that isn't recognised is an error listing the valid names, rather than
a silently empty table. Partition names are *not* checked up front, since a job in the window may
sit on a partition that no longer exists; if a filter matches nothing, the output lists the
partitions and states actually present in that window.

Note that `job-history` also reports jobs that are still `PENDING` or `RUNNING`, so
`--exclude-state pending,running` is the way to restrict it to jobs that have actually finished.

### Partition selection

`interactive-job`, `run-jupyter` and `submit-job` query `sinfo` at startup and show only partitions that allow interactive jobs (time limit ≤ 4h). Availability is shown in idle/total GPUs for GPU partitions, idle/total nodes for CPU partitions (down/draining nodes excluded from both). Two virtual options are added:

- `any-gpu` — picks whichever fast GPU partition has the most idle GPUs right now
- `any-cpu` — same for CPU partitions, ranked by idle nodes

GPU vs CPU is detected from each partition's GRES field, so new partitions added to the cluster appear automatically.

### Remembering settings

After your first run, `interactive-job`, `run-jupyter` and `submit-job` save your choices (partition, GPUs, memory, CPUs, ...) to `~/.interactive-job-last` / `~/.run-jupyter-last` / `~/.submit-job-last`. Subsequent runs offer to reuse them with a single Enter.

### Submitting batch jobs

`submit-job` targets the common case: run one command with N GPUs on some partition, no hand-written `.batch` file needed. It's modeled on the pattern of `--nodes 1 --ntasks-per-node 1`, split `--output`/`--error` logs, `source .env`, then a plain command:

```bash
$ cd ~/projects/my-project     # or wherever the project actually lives
$ submit-job
Command to run (e.g. python3 train.py --epochs 10): python3 train.py --dataset helhest --log_path ./logs/temporal
Job name [default=train]:
# ... partition / GPUs / memory / CPUs / time limit / email notifications ...
Submitted batch job 123456
```

It writes logs to `slurm/out/<job-name>-<job-id>.{out,err}` and keeps a permanent copy of the exact script it submitted in `slurm/generated/<job-name>-<job-id>.sh` (unlike `run-jupyter`, which deletes its generated script after submission - a one-off batch job is worth keeping a reproducible record of, an ephemeral Jupyter kernel isn't).

Jobs that need `--array` or multiple backgrounded processes in one allocation are still better off as a hand-written `.batch` file - `submit-job` doesn't try to template those.

### Cluster usage report

`rci-load` is a corrected version of the server-provided `/usr/local/bin/rci_load`
node/partition usage report. You can't edit the server script, so the wrapper
patches a copy at runtime and runs that from `~/.cache/rci-config` (keyed by the
upstream file's hash, so it regenerates if the admins change the script).

Three upstream bugs are fixed, all of them field-width truncation:

- Running jobs are counted from `squeue`'s default format, whose partition column
  is clamped to 9 characters (`%.9P`). Any partition named longer than that -
  `h200extralong`, for example - never matches the full name Slurm reports
  elsewhere, so its `JOBS_R` column always reads **0** even while your job runs.
- Partition rows are printed 8 characters wide, so the row is labelled
  `h200extr` regardless of the real partition.
- Node rows are printed 5 characters wide, so `h20001` and `h20002` both appear
  as `h2000` and look like a duplicated row.

The wrapper is installed as a shell **function** named `rci_load` in your
`.bashrc` (see `configure_rci.sh`). A function is required because
`/usr/local/bin` comes *before* `~/rci-config/commands/rci` in `PATH`, so a
same-named file would never win. Typing `rci_load` therefore gives you the fixed
output with no new command to remember.

```bash
rci_load              # fixed report (the function)
command rci_load      # the untouched server script
RCI_LOAD_NO_PATCH=1 rci-load   # same, but explicitly unpatched
RCI_LOAD_QUIET=1 rci-load      # suppress the "patched N/7 upstream sites" notice
```

If the server script ever changes shape, the wrapper prints which patch sites it
could not apply and still runs, rather than failing - the notice is a hint to
check the offsets in `commands/rci/rci-load`. Note it fixes the *report*; the
upstream `expand_jobs` helper also has a separate latent bug (it matches `$_`
instead of its argument, so job-array fan-out is never counted for pending jobs)
that the wrapper deliberately leaves alone.

## Commands (locally)

| Command | What it does |
|---|---|
| `ssh-rci` | Opens an SSH session to `login3.rci.cvut.cz` using `$RCI_USER`. |
| `rci-tunnel [node] [port]` | Opens an SSH tunnel from your machine to a compute node. Called with no args it prompts interactively. `run-jupyter` prints the exact invocation you can copy-paste. |

## Typical workflow: remote Jupyter

On RCI:

```bash
$ run-jupyter
# (select project, partition, resources — or reuse last)
# ... job starts ...
On your local machine, run:
    rci-tunnel n22 9999
```

Locally:

```bash
$ rci-tunnel n22 9999
```

Then open `http://localhost:9999` in your browser.

## Home directory layout

```
~/
├── .bashrc
├── rci-config/                # This repo — MUST be cloned here
├── projects/
│   ├── project-1/             # Uses RCI modules via .env
│   │   ├── .env
│   │   └── ...
│   ├── project-2/             # Uses uv / venv
│   │   ├── .venv/
│   │   ├── pyproject.toml
│   │   └── ...
│   └── project-3/             # Uses a Singularity container in /mnt/personal
│       └── ...
```

Personal storage (`/mnt/personal/<user>`) is used for datasets and Singularity images:

```
/mnt/personal/<user>/
└── singularity/
    ├── project-3.sif
    └── base.sif               # Optional fallback image
```
