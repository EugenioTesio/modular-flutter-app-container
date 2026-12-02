#!/usr/bin/env bash
# SessionStart hook of the container repository.
#
# Claude Code loads agents only from the .claude/agents/ folder of the folder a
# session starts in. This script links every agent that a submodule defines in
# <submodule>/.claude/agents/*.md into .claude/agents/, so a session started
# here can use it. The links are relative and committed, so this script only
# changes something when a submodule adds or removes an agent.
#
# - It never replaces a regular file or a link to another submodule's agent:
#   it skips that name and says so on stderr.
# - It removes a link whose agent was removed, but only when that submodule is
#   checked out, so an uninitialized submodule leaves its links alone.
# - It prints nothing on stdout, because SessionStart output reaches Claude.
set -uo pipefail

root=${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
[[ -f "$root/.gitmodules" ]] || exit 0
agents="$root/.claude/agents"
mkdir -p "$agents"

for link in "$agents"/*.md; do
  [[ -L "$link" && ! -e "$link" ]] || continue
  target=$(readlink "$link")
  path=${target#../../}
  path=${path%%/.claude/agents/*}
  [[ -e "$root/$path/.git" ]] && rm -f "$link"
done

while read -r _ path; do
  for agent in "$root/$path"/.claude/agents/*.md; do
    [[ -f "$agent" ]] || continue
    name=$(basename "$agent")
    target="../../$path/.claude/agents/$name"
    link="$agents/$name"
    if [[ -L "$link" ]]; then
      [[ "$(readlink "$link")" == "$target" ]] && continue
      echo "link-submodule-agents: $name already links to $(readlink "$link"), so $path's agent isn't linked" >&2
    elif [[ -e "$link" ]]; then
      echo "link-submodule-agents: .claude/agents/$name is a container agent, so $path's agent isn't linked" >&2
    else
      ln -s "$target" "$link"
    fi
  done
done < <(git config --file "$root/.gitmodules" --get-regexp '^submodule\..*\.path$')

exit 0
