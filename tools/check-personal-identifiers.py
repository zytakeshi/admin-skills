#!/usr/bin/env python3
"""check-personal-identifiers — refuse personal identifiers in this PUBLIC repo: e-mail addresses, home-directory paths,
real IPv4 addresses, and account handles listed in a LOCAL file (the handles themselves are never committed here).

  tools/check-personal-identifiers.py --staged     lines added in the index (pre-commit hook)
  tools/check-personal-identifiers.py --tree REV   every tracked file at REV (pre-push hook: each pushed commit tip)
  tools/check-personal-identifiers.py --worktree   every tracked file in the working tree
  tools/check-personal-identifiers.py --install    write .git/hooks/pre-commit + pre-push (local, per clone)
Handles: one regex per line in $PERSONAL_IDS_FILE (default ~/.config/admin-skills/personal-identifiers.txt, # comments).
A missing file = handles not checked (WARN); the generic checks still run.
Allowed: RFC 5737 documentation IPs (192.0.2.x, 198.51.100.x, 203.0.113.x), loopback/private/link-local/0.x, example.*
domains and noreply addresses, `~/` paths, placeholder homes (/Users/you, /home/user, ...).
Exit 0 clean · 1 identifiers found (file:line: kind) · 2 usage or git error (a broken check never reads as clean).
"""
import os, re, subprocess, sys

SELF = "tools/check-personal-identifiers.py"
IDS = os.path.expanduser(os.environ.get("PERSONAL_IDS_FILE", "~/.config/admin-skills/personal-identifiers.txt"))
EMAIL = re.compile(r"[A-Za-z0-9._%+-]+@([A-Za-z0-9.-]+\.[A-Za-z]{2,})")
HOME = re.compile(r"/(?:Users|home)/([A-Za-z0-9._-]+)")
IPV4 = re.compile(r"(?<![0-9.])(?:[0-9]{1,3}\.){3}[0-9]{1,3}(?![0-9.])")
PLACEHOLDER_HOMES = {"you", "user", "username", "me", "USER", "runner", "name", "example"}
DOC_IPS = ("192.0.2.", "198.51.100.", "203.0.113.")


def git(*a):
    p = subprocess.run(["git", *a], capture_output=True, text=True, errors="replace")
    if p.returncode not in (0, 1):   # git grep: 1 = no match
        print(f"check-personal-identifiers: git {' '.join(a[:2])} failed: {p.stderr.strip()[:200]}", file=sys.stderr)
        sys.exit(2)
    return p.stdout


def real_ip(a):
    o = [int(x) for x in a.split(".")]
    if any(x > 255 for x in o) or a.startswith(DOC_IPS):
        return False
    if o[0] in (0, 10, 127, 255) or (o[0] == 192 and o[1] == 168) or (o[0] == 169 and o[1] == 254) or (o[0] == 172 and 16 <= o[1] <= 31):
        return False
    return True


def handles():
    try:
        pats = [l.strip() for l in open(IDS, encoding="utf-8") if l.strip() and not l.lstrip().startswith("#")]
    except FileNotFoundError:
        print(f"check-personal-identifiers: WARN no handle list at {IDS}: account handles NOT checked", file=sys.stderr)
        return None
    return re.compile("|".join(f"(?:{p})" for p in pats), re.I) if pats else None


def kinds(text, hre):
    out = []
    if hre and hre.search(text):
        out.append("account handle")
    for m in EMAIL.finditer(text):
        d, local = m.group(1).lower(), m.group(0).split("@")[0].lower()
        if not (d.startswith("example.") or local in ("noreply", "no-reply") or d == "users.noreply.github.com"):
            out.append("e-mail"); break
    for m in HOME.finditer(text):
        if m.group(1) not in PLACEHOLDER_HOMES and not m.group(1).startswith("<"):
            out.append("home path"); break
    for m in IPV4.finditer(text):
        if real_ip(m.group(0)):
            out.append(f"IPv4 {m.group(0)}"); break
    return out


def lines_staged():
    f = n = None
    for l in git("diff", "--cached", "-U0", "--no-color", "--diff-filter=ACMR").splitlines():
        if l.startswith("+++ "):
            f = l[6:] if l.startswith("+++ b/") else None
        elif l.startswith("@@"):
            n = int(re.search(r"\+(\d+)", l).group(1))
        elif l.startswith("+") and f is not None:
            yield f, n, l[1:]; n += 1


def lines_grep(rev=None):
    args = ["grep", "-n", "-I", "-e", ""] + ([rev] if rev else []) + ["--", ".", f":(exclude){SELF}"]
    for l in git(*args).splitlines():
        parts = l.split(":", 3 if rev else 2)
        if rev:
            parts = parts[1:]
        if len(parts) == 3:
            yield parts[0], parts[1], parts[2]


def install(top):
    for h, body in (("pre-commit", 'exec python3 "$(git rev-parse --show-toplevel)/tools/check-personal-identifiers.py" --staged\n'),
                    ("pre-push", 'rc=0\nwhile read -r lref lsha rref rsha; do\n  case "$lsha" in 0000000000000000000000000000000000000000) continue;; esac\n'
                                 '  python3 "$(git rev-parse --show-toplevel)/tools/check-personal-identifiers.py" --tree "$lsha" || rc=1\ndone\nexit $rc\n')):
        f = os.path.join(top, ".git", "hooks", h)
        if os.path.exists(f) and "check-personal-identifiers" not in open(f).read():
            print(f"check-personal-identifiers: {f} exists and is not ours; add the call by hand", file=sys.stderr); return 2
        with open(f, "w") as fh:
            fh.write("#!/bin/sh\n# public-repo identifier check (tools/check-personal-identifiers.py)\n" + body)
        os.chmod(f, 0o755)
    print("installed .git/hooks/pre-commit + pre-push"); return 0


def main(a):
    top = git("rev-parse", "--show-toplevel").strip()
    if not top:
        print("check-personal-identifiers: not in a git repo", file=sys.stderr); return 2
    os.chdir(top)
    if a[:1] == ["--install"]:
        return install(top)
    if a[:1] == ["--staged"]:
        src = ((f, n, t) for f, n, t in lines_staged() if f != SELF)
    elif a[:1] == ["--tree"] and len(a) == 2:
        src = lines_grep(a[1])
    elif a[:1] == ["--worktree"]:
        src = lines_grep()
    else:
        print(__doc__.strip().split("\n\n")[1], file=sys.stderr); return 2
    hre = handles()
    bad = 0
    for f, n, t in src:
        k = kinds(t, hre)
        if k:
            bad += 1; print(f"{f}:{n}: {', '.join(k)}")
    if bad:
        print(f"check-personal-identifiers: REFUSED — {bad} line(s) with personal identifiers (public repo)", file=sys.stderr)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
