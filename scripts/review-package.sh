#!/bin/bash
# Usage: review-package.sh <journal-dir> <N> [path...]   (run inside the repo, any subdir)
# Marks untracked, not-ignored files (outside .superpowers/) with `git add -N`, then writes
# `git diff --stat` + `git diff` (working tree vs index) to <journal-dir>/task-N-review.diff
# and prints that path. With paths (relative to the repo root) only untracked files under
# them are marked and only they are diffed; without paths: the whole working tree. Index = work already accepted, so it is not part of the diff.
# Never `git add` without -N, never commits. Exit 1 + stderr on a bad setup.
# Plain bash 3.2; no here-docs.

die() { printf 'review-package: %s\n' "$1" >&2; exit 1; }

[ $# -ge 2 ] || die "usage: review-package.sh <journal-dir> <N> [path...]"
jdir=$1 n=$2
shift 2
case "$n" in ''|*[!0-9]*) die "task number must be digits: $n" ;; esac
[ -d "$jdir" ] || die "journal dir missing: $jdir"
jdir=$(cd "$jdir" && pwd) || die "journal dir not accessible"
root=$(git rev-parse --show-toplevel 2>/dev/null) || die "not a git repository"
cd "$root" || die "cannot enter $root"

# A typo in a task path would give an empty package that looks like "no changes".
# Valid = exists now, or is tracked (a file the task deletes).
for p in "$@"; do
  [ -n "$p" ] || die "empty path argument"
  [ -e "$p" ] || git ls-files --error-unmatch -- "$p" >/dev/null 2>&1 || die "path not found (relative to repo root): $p"
done

# NUL-safe loop: paths with spaces or newlines survive
git ls-files --others --exclude-standard -z -- "$@" | while IFS= read -r -d '' f; do
  case "$f" in .superpowers/*) continue ;; esac
  git add -N -- "$f"
done

dest="$jdir/task-$n-review.diff"
{ git diff --stat -- "$@"; git diff -- "$@"; } > "$dest" || die "cannot write $dest"
printf '%s\n' "$dest"
