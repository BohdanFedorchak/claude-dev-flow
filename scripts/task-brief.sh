#!/bin/bash
# Usage: task-brief.sh <plan-file> <N>
# Prints the section of "### Task N:" up to the next "### Task" or "## " heading, minus
# anything that would make an implementer commit: lines with "git commit"/"git push",
# a "Step k: Commit" step, fenced blocks made only of git add/commit lines.
# Exit 1 + one line on stderr (nothing on stdout) on bad args, unreadable file, task not found.
# Plain bash 3.2 + awk; no here-docs.

die() { printf 'task-brief: %s\n' "$1" >&2; exit 1; }

[ $# -eq 2 ] || die "usage: task-brief.sh <plan-file> <N>"
plan=$1 n=$2
[ -f "$plan" ] && [ -r "$plan" ] || die "cannot read plan file: $plan"
case "$n" in ''|*[!0-9]*) die "task number must be digits: $n" ;; esac

out=$(awk -v n="$n" '
function flush(   i, only, t) {
  only = 1; t = 0
  for (i = 2; i < nb; i++) {
    if (buf[i] ~ /^[ \t]*$/) continue
    t++
    if (buf[i] !~ /^[ \t]*git (add|commit)([ \t]|$)/) only = 0
  }
  if (t > 0 && only) { nb = 0; return }
  for (i = 1; i <= nb; i++) emit(buf[i])
  nb = 0
}
function emit(l) {
  if (l ~ /git commit|git push/) return
  print l
}
BEGIN { insec = 0; infence = 0; skip = 0; nb = 0; found = 0 }
{
  line = $0
  if (!insec) {
    if (index(line, "### Task " n ":") == 1) { insec = 1; found = 1; print line }
    next
  }
  if (!infence && (line ~ /^### Task/ || line ~ /^## /)) exit
  isfence = (line ~ /^[ \t]*```/)
  if (infence) {
    if (skip) { if (isfence) infence = 0; next }
    buf[++nb] = line
    if (isfence) { infence = 0; flush() }
    next
  }
  if (isfence) {
    infence = 1
    if (!skip) { nb = 0; buf[++nb] = line }
    next
  }
  if (line ~ /^[ \t]*(- \[.\] )?\*\*Step [0-9]+: *[Cc]ommit/) { skip = 1; next }
  if (skip) {
    if (line ~ /^[ \t]*(- \[.\] )?\*\*Step [0-9]+/) skip = 0
    else next
  }
  emit(line)
}
END { if (infence && !skip && nb > 0) flush(); if (!found) exit 3 }
' "$plan"); code=$?
[ "$code" -eq 0 ] || die "task $n not found in $plan"
printf '%s\n' "$out"
