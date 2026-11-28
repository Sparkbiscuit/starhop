#!/bin/bash
# Removes agent worktrees (.claude/worktrees/agent-*) whose work is already on main and that hold nothing
# unsaved. Each one is a full copy of the project with its own build products, about 5 GB, and the Agent
# tool keeps them after the agent finishes; 23 of them had filled the disk to 8 GB free (2026-11-18).
#
# Safe by construction: a worktree is removed only if its HEAD is an ancestor of main but not on main's own first-parent line (a fresh worktree with no commits of its own is kept), and `git status`
# shows nothing but untracked build output. Its branch stays, so nothing is lost. Run it after merging an
# agent's branch, or with --dry-run to see what it would do.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
dry=0
[ "${1:-}" = "--dry-run" ] && dry=1

before=$(df -k "$root" | awk 'NR==2 {print $4}')
removed=0
kept=0
while IFS= read -r line; do
  case "$line" in
    "worktree "*) wt="${line#worktree }" ;;
    "HEAD "*) head="${line#HEAD }" ;;
    "")
      if [[ "${wt:-}" == "$root/.claude/worktrees/agent-"* ]]; then
        name="${wt##*/}"
        if ! git merge-base --is-ancestor "$head" main 2>/dev/null; then
          echo "keep   $name: not merged into main"
          kept=$((kept + 1))
        elif [ -n "$(git rev-list --first-parent main | grep -x "$head")" ]; then
          # HEAD sits on main's own line: the worktree has no commits of its own, which is what a
          # running agent's fresh worktree looks like (2026-11-28: one was removed under its agent).
          echo "keep   $name: no commits of its own (may be an agent just started)"
          kept=$((kept + 1))
        elif git -C "$wt" status --porcelain | grep -v -e '^?? build/' -e '__pycache__' -e '^?? \.build' -q; then
          echo "keep   $name: has unsaved changes"
          kept=$((kept + 1))
        elif [ "$dry" = 1 ]; then
          echo "would remove $name"
        else
          git worktree remove -f -f "$wt"
          echo "removed $name"
          removed=$((removed + 1))
        fi
      fi
      wt=""; head=""
      ;;
  esac
done < <(git worktree list --porcelain; echo)
git worktree prune

after=$(df -k "$root" | awk 'NR==2 {print $4}')
echo "removed $removed, kept $kept; free space $((before / 1048576)) GB -> $((after / 1048576)) GB"
