#!/bin/bash
# Self-check for `rci status|wait|logs` against fake SLURM commands; needs no cluster.
set -euo pipefail
RCI=$(dirname "$(realpath "$0")")/rci
T=$(mktemp -d); trap 'rm -r -- "${T:?}"' EXIT
mkdir -p "$T/bin" "$T/.rci/jobs" "$T/src"
cat >"$T/bin/squeue" <<'S'
#!/bin/bash
case "$*" in *"-j 0"*) exit 0 ;; *"-j 12 "*) echo '12 DependencyNeverSatisfied' ;; *"-j 10"* | *-r*--me*) echo 'Q|10_3|PENDING|0:00|5:00||(Priority)|cpu|arr' ;; esac
S
cat >"$T/bin/sacct" <<'S'
#!/bin/bash
case "$*" in
    *99*) ;;
    *"-j 12"*) echo '12|PENDING' ;;
    *"-o JobID,State "*) printf '%s\n' '10_0|COMPLETED' '10_1|COMPLETED' '10_2|FAILED' ;;
    *) printf '%s\n' '10_0|COMPLETED|00:00:09|00:05:00|0:0|n1|cpu|arr|' '10_0.batch|COMPLETED|00:00:09||0:0|n1||batch|2048.00M' \
        '10_1|COMPLETED|00:01:00|00:05:00|0:0|n2|cpu|arr|' '10_2|FAILED|00:00:03|00:05:00|3:0|n1|cpu|arr|' \
        '10_[3]|PENDING|00:00:00|00:05:00|0:0|None|cpu|arr|' '11|COMPLETED|00:00:01|00:15:00|0:0|n1|cpu|rci-cleanup|' ;;
esac
S
printf '#!/bin/bash\nexit 1\n' >"$T/bin/scontrol"
chmod +x "$T"/bin/*
printf 'snap=/gone\nsrc=%q\nstdout=/gone/o_4294967294\nstderr=/gone/o_4294967294\n' "$T/src" >"$T/.rci/jobs/10"
echo boom >"$T/src/o_2"
run() { env -u RCI_HOST HOME="$T" PATH="$T/bin:$PATH" RCI_POLL=0 timeout 20 "$RCI" "$@"; }
has() { grep -qF -- "$2" <<<"$1" || { echo "FAIL: no '$2' in:"; echo "$1"; exit 1; }; }

out=$(run status)
has "$out" $'10 x2\tCOMPLETED\t00:01:00/00:05:00\t0:0\t2.0G\t(several)'
has "$out" $'10_2\tFAILED'
has "$out" $'10_3\tPENDING'
! grep -q 'rci-cleanup\|10_\[3\]' <<<"$out" || { echo "FAIL: extra rows: $out"; exit 1; }
rc=0; out=$(run wait 10) || rc=$?
[ "$rc" = 1 ] || { echo "FAIL: wait exit $rc"; exit 1; }
has "$out" boom
rc=0; out=$(run wait 99 2>&1) || rc=$?
[ "$rc" = 1 ] && has "$out" "unknown job: 99"
rc=0; out=$(run wait 12 2>&1) || rc=$?
[ "$rc" = 1 ] && has "$out" "never be satisfied: 12"
echo ok
