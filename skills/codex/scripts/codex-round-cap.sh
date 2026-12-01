#!/usr/bin/env bash
# codex-round-cap.sh — hard backstop for review loops (mistakes-prevention 2026-12-01).
# Real past mistake: the daily-purge lane ran 26 Codex review rounds (12-01 07:26) although codexloop says 3, or 6 for
# prod/money/auth. The text rule did not hold, so codex-guard.sh calls this before every launch.
#
# Usage: codex-round-cap.sh <TASK_ID> <codex command...>
#   Counts only REVIEW runs (argv has `--sandbox read-only` or `--profile review`); implementer runs pass uncounted.
#   Key = the CHANGE under review, derived from the codex argv, never from a free caller id (Codex review 12-01 P1:
#   CODEX_LOOP_ID reset the count, and the refusal text even told the caller to set it):
#     git repo, feature branch      → repo top-level + branch            (any session, any loop id: one count)
#     git repo, main/master/detached → repo top-level + branch + session (unrelated changes on main stay apart)
#     not a git repo                → directory + session
#   The directory is `--cd`/`-C` from the argv, else $PWD. Session = CLAUDE_CODE_SESSION_ID, else ORCA_TERMINAL_HANDLE,
#   else "nosession" (still counted). CODEX_LOOP_ID is only a label in the log now.
#   Window: rolling 24 h. Cap: 6. CODEX_ROUND_CAP may only LOWER it. Round CAP+1 → exit 6 (STATUS ROUND_CAP) unless
#   CODEX_ROUND_REASON (>= 10 chars) names why; that round is logged in the counter AND the audit log.
#   Escalate on ROUND_CAP: stop the loop and send the open P1 list to the chief (design problem, not a review problem).
# Exit: 0 allowed · 6 refused (ROUND_CAP) · 7 counter error (state dir, lock, read or append failed): fail LOUD, launch
#   nothing (Codex review 12-01 P1: a failed append exited 0, so enforcement vanished silently). Fix the state dir, rerun.
# Test seam: CODEX_ROUND_DIR is honoured only under a temp HOME (a real run cannot point the counter at a fresh dir).
set -u
set -o pipefail
TASK_ID="${1:?task id}"; shift
review=0; prev=""; cd_dir=""
for a in "$@"; do
  [ "$prev" = "--sandbox" ] && [ "$a" = "read-only" ] && review=1
  [ "$prev" = "--profile" ] && [ "$a" = "review" ] && review=1
  { [ "$prev" = "--cd" ] || [ "$prev" = "-C" ]; } && cd_dir="$a"
  case "$a" in --sandbox=read-only|--profile=review) review=1;; --cd=*) cd_dir="${a#--cd=}";; esac
  prev="$a"
done
[ "$review" = 1 ] || exit 0
err() { echo "codex-round-cap: COUNTER_ERROR — $1. Nothing launched: fix it and rerun (a broken counter must not drop the cap)."; exit 7; }
case "$HOME" in /var/folders/*|/private/var/folders/*|/tmp/*|/private/tmp/*) testhome=1;; *) testhome=0;; esac
DIR="$HOME/ops/state/codex-rounds"
AUDIT="$HOME/ops/logs/codex-round-cap-audit.log"
if [ -n "${CODEX_ROUND_DIR:-}" ]; then
  if [ "$testhome" = 1 ]; then DIR="$CODEX_ROUND_DIR"
  else echo "codex-round-cap: WARN CODEX_ROUND_DIR ignored outside a test HOME (it would reset the count)" >&2; fi
fi
mkdir -p "$DIR" 2>/dev/null && [ -w "$DIR" ] || err "state dir $DIR not writable"
command -v python3 >/dev/null || err "python3 not found (the counter lock needs it)"
sess="${CLAUDE_CODE_SESSION_ID:-${ORCA_TERMINAL_HANDLE:-nosession}}"
dir="${cd_dir:-$PWD}"
dir="$(cd "$dir" 2>/dev/null && pwd -P)" || dir="${cd_dir:-$PWD}"
top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)"
if [ -n "$top" ]; then
  branch="$(git -C "$top" symbolic-ref --short -q HEAD 2>/dev/null)"
  case "${branch:-}" in
    ""|main|master) ident="git|$top|${branch:-detached}|$sess";;
    *) ident="git|$top|$branch";;
  esac
else
  ident="dir|$dir|$sess"
fi
key=$(printf '%s' "$ident" | shasum -a 256 | cut -c1-16) || err "shasum failed"
[ -n "$key" ] || err "empty key"
F="$DIR/$key.log"
CAP=6
if [ -n "${CODEX_ROUND_CAP:-}" ]; then
  case "$CODEX_ROUND_CAP" in *[!0-9]*|"") ;; *) [ "$CODEX_ROUND_CAP" -lt "$CAP" ] && CAP="$CODEX_ROUND_CAP";; esac
fi
audit() { mkdir -p "$(dirname "$AUDIT")" 2>/dev/null; printf '%s %s key=%s ident=%s task=%s loop=%s\n' "$(date +%FT%T)" "$1" "$key" "$ident" "$TASK_ID" "${CODEX_LOOP_ID:-}" >> "$AUDIT" 2>/dev/null \
  || echo "codex-round-cap: WARN audit log not writable ($AUDIT)" >&2; }
if [ -n "${CODEX_ROUND_CAP:-}" ] || [ -n "${CODEX_ROUND_DIR:-}" ]; then audit "override cap=${CODEX_ROUND_CAP:-default}->$CAP dir=${CODEX_ROUND_DIR:-default}"; fi
[ -n "${CODEX_LOOP_ID:-}" ] && echo "codex-round-cap: note CODEX_LOOP_ID is a label only; it does not reset the count (key = the change)" >&2
now=$(date +%s)
label="$TASK_ID${CODEX_LOOP_ID:+ loop=$CODEX_LOOP_ID}"
reason="${CODEX_ROUND_REASON:-}"
# Count + decide + append under ONE lock held by ONE process (Codex review 2, 12-01: the old re-exec trusted a
# caller-settable CODEX_ROUND_LOCKED marker, so a caller could skip the lock). 0 allowed · 6 refused · 8 allowed by
# reason · 7 error.
out=$(python3 - "$DIR/.lock" "$F" "$CAP" "$now" "$label" "$reason" <<'PY'
import fcntl, sys
lock, f, cap, now, label, reason = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), sys.argv[5], sys.argv[6]
try:
    lk = open(lock, "a")
    fcntl.flock(lk, fcntl.LOCK_EX)
    try:
        lines = open(f, encoding="utf-8", errors="replace").read().splitlines()
    except FileNotFoundError:
        lines = []
    n = sum(1 for l in lines if len(l.split()) >= 2 and l.split()[1] == "round" and l.split()[0].isdigit() and int(l.split()[0]) >= now - 86400)
    if n >= cap:
        if len(reason) >= 10:
            with open(f, "a") as log:   # close inside try: a flush error must reach the handler (Codex review 3)
                log.write(f"{now} round {label} override {' '.join(reason.split())}\n")
            print(n); sys.exit(8)
        print(n); sys.exit(6)
    with open(f, "a") as log:
        log.write(f"{now} round {label}\n")
    print(n); sys.exit(0)
except SystemExit:
    raise
except Exception as e:
    print(f"{type(e).__name__}: {e}"); sys.exit(7)
PY
); rc=$?
case $rc in
  0) exit 0;;
  8) audit "round-over-cap n=$((out+1)) reason=$(printf '%s' "$reason" | tr '\n' ' ')"
     echo "codex-round-cap: round $((out+1)) over cap $CAP allowed by CODEX_ROUND_REASON (logged + audited)" >&2
     exit 0;;
  6) echo "codex-round-cap: REFUSED — this change already had $out Codex review rounds in 24 h (cap $CAP; key: ${ident%%|*} ${top:-$dir} ${branch:-})."
     echo "A change still producing P1s at round $CAP has a design problem: stop the loop and send the open P1 list to the chief."
     echo "Do NOT fall back to another reviewer to keep looping. One more round only with CODEX_ROUND_REASON='<who asked + why>' (audited)."
     exit 6;;
  *) err "counter $F / lock failed (${out:-rc $rc})";;
esac
