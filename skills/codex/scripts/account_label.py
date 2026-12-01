"""account_label — resolve a review-lane account label and migrate its local files on first use.

Old local labels map to current ones through a LOCAL file (never in this repo, so no personal handle is published):
  ~/.config/review-lanes/account-aliases     lines "old-label new-label" (# comments allowed)
resolve(label)                 -> the current label
migrate(label, path_for)       -> path_for(label); when that path is missing and path_for(<old label>) exists, the old
                                  file or directory is moved to the new name first (first run after a rename). Never
                                  overwrites an existing new path.
"""
import os

ALIASES = os.path.expanduser(os.environ.get("REVIEW_LANES_ALIASES", "~/.config/review-lanes/account-aliases"))


def _aliases():
    out = {}
    try:
        for line in open(ALIASES, encoding="utf-8"):
            parts = line.split("#", 1)[0].split()
            if len(parts) == 2:
                out[parts[0]] = parts[1]
    except FileNotFoundError:
        pass
    return out


def resolve(label):
    return _aliases().get(label, label)


def migrate(label, path_for):
    new = path_for(label)
    if os.path.exists(new):
        return new
    for old_label, cur in _aliases().items():
        old = path_for(old_label)
        if cur == label and os.path.exists(old):
            os.makedirs(os.path.dirname(new) or ".", exist_ok=True)
            os.replace(old, new)
            break
    return new
