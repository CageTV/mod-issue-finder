#!/usr/bin/env bash
# Put mod-issue-finder where an AI agent looks for skills.
#
#   bash install.sh                          into this folder (.claude/skills + .agents/skills)
#   bash install.sh --project "D:/Mods/MyMod" into that project
#   bash install.sh --home                   into your user profile (every project)
#   bash install.sh --claude-only|--codex-only
#
# Copies this folder's script, SKILL.md, AGENTS.md, LESSONS.md and LICENSE. Writes nothing else, deletes nothing.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
target="$(pwd)"
claude=1
codex=1
while [ $# -gt 0 ]; do
  case "$1" in
    --project) target="${2:?--project needs a folder}"; shift 2 ;;
    --home) target="${USERPROFILE:-$HOME}"; shift ;;
    --claude-only) codex=0; shift ;;
    --codex-only) claude=0; shift ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

[ -d "$target" ] || { echo "not a folder: $target" >&2; exit 2; }
[ -f "$here/mod-issue-finder.py" ] || { echo "mod-issue-finder.py is missing from $here" >&2; exit 2; }

install_into() {
  dest="$1/skills/mod-issue-finder"
  mkdir -p "$dest"
  cp "$here/mod-issue-finder.py" "$here/SKILL.md" "$here/LICENSE" "$dest/"
  for extra in AGENTS.md LESSONS.md; do [ -f "$here/$extra" ] && cp "$here/$extra" "$dest/"; done
  echo "installed -> $dest"
}

if [ "$claude" = 1 ]; then install_into "$target/.claude"; fi
if [ "$codex" = 1 ]; then install_into "$target/.agents"; fi

cat <<'DONE'

Next:
  - Claude Code / Codex pick the skill up from that folder; the tool is mod-issue-finder.py beside SKILL.md.
  - Any other agent, or a chat AI: give it AGENTS.md and the path to mod-issue-finder.py.
  - A one-mod check needs no configuration:
      python "<dest>/mod-issue-finder.py" --mod "C:/path/to/your/mod"
DONE
