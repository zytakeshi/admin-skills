#!/usr/bin/env bash
# Gate for the review-round cap. Real past mistake: 26 Codex review rounds in one lane (12-01 07:26).
# Codex review 12-01 P1 cases: a free CODEX_LOOP_ID / a new session reset the count; a failed counter append exited 0.
# Replays review runs through codex-guard.sh with a fake codex (writes one JSONL line + a result) inside temp git repos.
# Usage: test_codex_round_cap.sh [codex-guard.sh path]. Temp HOME + temp state dir; never runs codex.
G="$(cd "$(dirname "${1:-$0}")" && pwd -P)/$(basename "${1:-codex-guard.sh}")"
D=$(mktemp -d); export HOME="$D/home" CODEX_ROUND_DIR="$D/state" CLAUDE_CODE_SESSION_ID="test-session-$$" CODEX_GUARD_POLL=1
mkdir -p "$HOME"
unset CODEX_LOOP_ID CODEX_ROUND_REASON CODEX_ROUND_CAP ORCA_TERMINAL_HANDLE
mkrepo() { git init -q -b main "$1" && git -C "$1" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init && { [ -z "${2:-}" ] || git -C "$1" checkout -q -b "$2"; }; }
R="$D/repo"; mkrepo "$R" fix-purge-batch
M="$D/repo-main"; mkrepo "$M"
N="$D/plain"; mkdir -p "$N"
fake() { # $1=task $2=dir, rest = extra argv (mode flags, ignored by the fake)
  local t="$1" d="$2"; shift 2
  bash "$G" "$t" 60 -- sh -c 'echo "{\"type\":\"thread.started\"}"; echo "no findings" > "$0"' "/tmp/codex_result_$t.txt" --cd "$d" "$@" 2>&1 | grep '^STATUS:' | tail -1
}
fail=0; first_cap=""; bad=""
ok() { echo "PASS $1"; }; no() { echo "FAIL $1"; fail=1; }
for i in $(seq 1 26); do
  s=$(fake "rcap_$$_$i" "$R" --sandbox read-only)
  [ "$s" = "STATUS: ROUND_CAP" ] && [ -z "$first_cap" ] && first_cap=$i
  if [ "$i" -ge 7 ]; then   # every round from 7 on: refused, no result file, nothing launched
    [ "$s" = "STATUS: ROUND_CAP" ] && [ ! -e "/tmp/codex_result_rcap_$$_$i.txt" ] || bad="$bad $i"
  fi
done
[ "$first_cap" = 7 ] && [ -z "$bad" ] && ok "real 12-01 shape: 26 review rounds -> rounds 7..26 all refused, none launched" || no "first ROUND_CAP at '${first_cap:-never}' (want 7); not refused:${bad:- none}"
bash "$G" "rcap_$$_rc" 60 -- sh -c 'echo x' --cd "$R" --sandbox read-only >/dev/null 2>&1; rc=$?
[ $rc = 6 ] && ok "refused run exits 6" || no "refused run exit $rc (want 6)"
s=$(CODEX_LOOP_ID="new-change-$$" fake "rcap_$$_loop" "$R" --sandbox read-only); [ "$s" = "STATUS: ROUND_CAP" ] && ok "Codex P1: a new CODEX_LOOP_ID does NOT reset the count" || no "CODEX_LOOP_ID reset the count: $s"
s=$(CLAUDE_CODE_SESSION_ID="other-session-$$" fake "rcap_$$_sess" "$R" --sandbox read-only); [ "$s" = "STATUS: ROUND_CAP" ] && ok "Codex P1: another session on the same feature branch shares the count" || no "new session reset the count: $s"
s=$(cd "$R" && bash "$G" "rcap_$$_pwd" 60 -- sh -c 'echo "{\"type\":\"thread.started\"}"; echo ok > "$0"' "/tmp/codex_result_rcap_$$_pwd.txt" --sandbox read-only 2>&1 | grep '^STATUS:' | tail -1)
[ "$s" = "STATUS: ROUND_CAP" ] && ok "no --cd: \$PWD inside the repo gives the same key" || no "no --cd: $s"
s=$(CODEX_ROUND_CAP=50 fake "rcap_$$_cap50" "$R" --sandbox read-only); [ "$s" = "STATUS: ROUND_CAP" ] && ok "CODEX_ROUND_CAP=50 cannot raise the cap" || no "cap raised by env: $s"
git -C "$R" checkout -q -b other-change
s=$(fake "rcap_$$_br" "$R" --sandbox read-only); [ "$s" = "STATUS: COMPLETED" ] && ok "another branch = another change: own count" || no "other branch: $s"
git -C "$R" checkout -q fix-purge-batch
for i in 1 2 3 4 5 6; do fake "rcap_$$_m$i" "$M" --sandbox read-only >/dev/null; done
s=$(fake "rcap_$$_m7" "$M" --sandbox read-only); [ "$s" = "STATUS: ROUND_CAP" ] && ok "main branch: 7th round in one session refused" || no "main 7th: $s"
s=$(CLAUDE_CODE_SESSION_ID="other-session-$$" fake "rcap_$$_m8" "$M" --sandbox read-only); [ "$s" = "STATUS: COMPLETED" ] && ok "main branch: another session = another change" || no "main other session: $s"
s=$(fake "rcap_$$_plain" "$N" --sandbox read-only); [ "$s" = "STATUS: COMPLETED" ] && ok "non-git dir: own count (dir + session)" || no "non-git: $s"
echo "old review" > "/tmp/codex_result_rcap_$$_reuse.txt"; s=$(fake "rcap_$$_reuse" "$R" --sandbox read-only)
[ "$s" = "STATUS: ROUND_CAP" ] && [ ! -e "/tmp/codex_result_rcap_$$_reuse.txt" ] && ok "reused TASK_ID: old result moved aside before the refusal" || no "reused TASK_ID left an old result readable"
s=$(fake "rcap_$$_impl" "$R" --sandbox workspace-write); [ "$s" = "STATUS: COMPLETED" ] && ok "implementer run not counted" || no "implementer run: $s"
s=$(CODEX_ROUND_REASON="founder asked for one more round on the P1 fix" fake "rcap_$$_ovr" "$R" --profile review); [ "$s" = "STATUS: COMPLETED" ] && ok "override with reason allowed" || no "override: $s"
s=$(CODEX_ROUND_REASON="short" fake "rcap_$$_short" "$R" --profile review); [ "$s" = "STATUS: ROUND_CAP" ] && ok "short reason refused" || no "short reason: $s"
grep -q override "$D"/state/*.log 2>/dev/null && grep -q round-over-cap "$HOME/ops/logs/codex-round-cap-audit.log" 2>/dev/null && ok "override logged in counter + audit" || no "override not logged in both"
# Fail loud: a counter that cannot be appended -> exit 7 / COUNTER_ERROR, nothing launched (old code: exit 0, uncounted).
P="$D/plain2"; mkdir -p "$P"; fake "rcap_$$_p1" "$P" --sandbox read-only >/dev/null
f=$(ls -t "$D"/state/*.log | head -1); chmod 444 "$f"
bash "$G" "rcap_$$_ro" 60 -- sh -c 'echo "{\"type\":\"thread.started\"}"; echo x > "$0"' "/tmp/codex_result_rcap_$$_ro.txt" --cd "$P" --sandbox read-only > "$D/ro.out" 2>&1; rc=$?
chmod 644 "$f"
[ $rc = 7 ] && grep -q 'STATUS: COUNTER_ERROR' "$D/ro.out" && [ ! -e "/tmp/codex_result_rcap_$$_ro.txt" ] && ok "Codex P1: counter append fails -> exit 7 COUNTER_ERROR, nothing launched" || no "append failure: rc=$rc $(tail -1 "$D/ro.out")"
chmod 555 "$D/state"; s=$(fake "rcap_$$_rodir" "$D/plain3-missing" --sandbox read-only); chmod 755 "$D/state"
[ "$s" = "STATUS: COUNTER_ERROR" ] && ok "state dir lock not creatable -> COUNTER_ERROR" || no "unwritable state dir: $s"
# Codex review 2: a caller-set CODEX_ROUND_LOCKED must not skip the lock (5 rounds done, 4 parallel -> exactly 1 runs)
Q="$D/plain4"; mkdir -p "$Q"; for i in 1 2 3 4 5; do fake "rcap_$$_q$i" "$Q" --sandbox read-only >/dev/null; done
for i in 1 2 3 4; do ( CODEX_ROUND_LOCKED=1 fake "rcap_$$_qp$i" "$Q" --sandbox read-only > "$D/qp.$i" ) & done; wait
n=$(grep -l 'STATUS: COMPLETED' "$D"/qp.* | wc -l | tr -d ' ')
[ "$n" = 1 ] && ok "Codex2 P1: CODEX_ROUND_LOCKED=1 x4 in parallel at round 5 -> exactly 1 runs" || no "parallel with caller lock marker: $n ran (want 1)"
# Codex review 2: an unreadable counter (read fails, not append) -> COUNTER_ERROR, nothing launched
U="$D/plain5"; mkdir -p "$U"; fake "rcap_$$_u1" "$U" --sandbox read-only >/dev/null
f=$(ls -t "$D"/state/*.log | head -1); chmod 000 "$f"; s=$(fake "rcap_$$_u2" "$U" --sandbox read-only); chmod 644 "$f"
[ "$s" = "STATUS: COUNTER_ERROR" ] && ok "Codex2 P1: counter not readable -> COUNTER_ERROR" || no "unreadable counter: $s"
# Codex review 2: helper missing -> COUNTER_ERROR exit 7, nothing launched
H="$D/guardcopy"; mkdir -p "$H"; cp "$G" "$H/codex-guard.sh"
bash "$H/codex-guard.sh" "rcap_$$_nohelper" 60 -- sh -c 'echo "{\"type\":\"thread.started\"}"; echo x > "$0"' "/tmp/codex_result_rcap_$$_nohelper.txt" --cd "$U" --sandbox read-only > "$D/nh.out" 2>&1; rc=$?
[ $rc = 7 ] && grep -q 'STATUS: COUNTER_ERROR' "$D/nh.out" && [ ! -e "/tmp/codex_result_rcap_$$_nohelper.txt" ] && ok "Codex2 P1: helper missing -> exit 7 COUNTER_ERROR, nothing launched" || no "missing helper: rc=$rc"
for f in /tmp/codex_result_rcap_$$_* /tmp/codex_events_rcap_$$_* /tmp/codex_status_rcap_$$_* /tmp/codex_*_rcap_$$_*.stale-*; do [ -e "$f" ] && mv "$f" "$D/"; done
mv "$D" "${TMPDIR:-/tmp}/codex-round-cap-test-done-$$"
[ $fail = 0 ] && echo "RESULT ALL PASS" || echo "RESULT FAIL"; exit $fail
