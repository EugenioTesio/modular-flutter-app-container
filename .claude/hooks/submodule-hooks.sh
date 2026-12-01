#!/usr/bin/env bash
# PostToolUse hook of the container repository, for Edit, Write, and MultiEdit.
#
# Claude Code loads hooks only from the folder a session starts in, so a
# session started here never runs the hooks that a submodule declares in its
# own .claude/settings.json. This script forwards them:
#
# 1. It finds the submodule, listed in .gitmodules, that holds the edited file.
# 2. It runs that submodule's PostToolUse command hooks whose matcher fits the
#    tool, with the same input, from the submodule's folder, and with
#    CLAUDE_PROJECT_DIR set to that folder.
# 3. It merges their output into one response, prefixed with the submodule's
#    path so Claude knows where their relative paths point.
#
# Limits:
# - Only "command" hooks run. Hooks with an `if` condition, and prompt, agent,
#   http, and mcp_tool hooks, are skipped.
# - Each hook gets its own `timeout` (default 60 seconds).
# - A hook that exits 2 blocks as it would on its own: its stderr reaches
#   Claude. Any other failure is shown to the user and doesn't block.
set -uo pipefail

command -v jq >/dev/null 2>&1 || exit 0

root=${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
input=$(cat)
tool=$(jq -r '.tool_name // empty' <<<"$input" 2>/dev/null) || exit 0
file=$(jq -r '.tool_input.file_path // empty' <<<"$input" 2>/dev/null) || exit 0
[[ -n "$tool" && -n "$file" && -f "$root/.gitmodules" ]] || exit 0

submodule=""
while read -r _ path; do
  case "$file" in
    "$root/$path/"*) submodule=$path; break ;;
  esac
done < <(git config --file "$root/.gitmodules" --get-regexp '^submodule\..*\.path$')
[[ -n "$submodule" ]] || exit 0

dir="$root/$submodule"
settings="$dir/.claude/settings.json"
[[ -f "$settings" ]] || exit 0

hooks=$(jq -c --arg tool "$tool" '
  (.hooks.PostToolUse // [])[]
  | select((.matcher // "") as $m
      | $m == "" or $m == "*" or ($tool | test("^(" + $m + ")$")))
  | (.hooks // [])[]
  | select(.type == "command" and .if == null)' "$settings" 2>/dev/null) || exit 0
[[ -n "$hooks" ]] || exit 0

contexts=""
reasons=""
messages=""
blocking=""
stop=""
out=$(mktemp)
err=$(mktemp)
trap 'rm -f "$out" "$err"' EXIT

append() { # append <current> <text>: joins non-empty texts with a blank line.
  if [[ -z "$1" ]]; then printf '%s' "$2"; else printf '%s\n\n%s' "$1" "$2"; fi
}

while IFS= read -r hook; do
  [[ -n "$hook" ]] || continue
  command=$(jq -r '.command' <<<"$hook")
  timeout=$(jq -r '.timeout // 60' <<<"$hook")
  args=()
  while IFS= read -r arg; do args+=("$arg"); done < <(jq -r '(.args // [])[]' <<<"$hook")

  if jq -e 'has("args")' <<<"$hook" >/dev/null; then
    run=("$command" ${args[@]+"${args[@]}"})
  else
    run=(bash -c "$command")
  fi
  (cd "$dir" && CLAUDE_PROJECT_DIR="$dir" perl -e 'alarm shift; exec @ARGV or die "$!\n"' "$timeout" "${run[@]}") \
    <<<"$input" >"$out" 2>"$err"
  code=$?

  if [[ $code -eq 2 ]]; then
    blocking=$(append "$blocking" "$(cat "$err")")
    continue
  elif [[ $code -eq 142 ]]; then
    messages=$(append "$messages" "Hook \`$command\` of $submodule timed out after ${timeout} s.")
    continue
  elif [[ $code -ne 0 ]]; then
    messages=$(append "$messages" "Hook \`$command\` of $submodule failed (exit $code): $(head -c 500 "$err")")
    continue
  fi

  jq -e 'type == "object"' "$out" >/dev/null 2>&1 || continue
  contexts=$(append "$contexts" "$(jq -r '.hookSpecificOutput.additionalContext // empty' "$out")")
  if [[ "$(jq -r '.decision // empty' "$out")" == "block" ]]; then
    reasons=$(append "$reasons" "$(jq -r '.reason // empty' "$out")")
  fi
  messages=$(append "$messages" "$(jq -r '.systemMessage // empty' "$out")")
  if [[ "$(jq -r '.continue // true' "$out")" == "false" ]]; then
    stop=$(append "$stop" "$(jq -r '.stopReason // "Stopped by a hook."' "$out")")
  fi
done <<<"$hooks"

prefix="From the hooks of the $submodule submodule. Paths below are relative to $submodule/, and any agent named here must work in $submodule/: say so in its prompt."

if [[ -n "$blocking" ]]; then
  printf '%s\n\n%s\n' "$prefix" "$blocking" >&2
  exit 2
fi

[[ -n "$contexts$reasons$messages$stop" ]] || exit 0
[[ -n "$contexts" ]] && contexts="$prefix"$'\n\n'"$contexts"
[[ -n "$reasons" ]] && reasons="$prefix"$'\n\n'"$reasons"

jq -n --arg contexts "$contexts" --arg reasons "$reasons" --arg messages "$messages" --arg stop "$stop" '
  {}
  + (if $contexts != "" then {hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $contexts}} else {} end)
  + (if $reasons != "" then {decision: "block", reason: $reasons} else {} end)
  + (if $messages != "" then {systemMessage: $messages} else {} end)
  + (if $stop != "" then {continue: false, stopReason: $stop} else {} end)'
