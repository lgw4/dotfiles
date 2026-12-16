#!/usr/bin/env sh
# PreToolUse hook for the Agent tool. Refuses a call that passes `model` or
# `effort` when the named agent's definition already sets that field, so the
# definition's own choice is never overridden.

input=$(cat)

agent=$(printf '%s' "$input" | jq -r '.tool_input.subagent_type // empty')
[ -n "$agent" ] || exit 0

cwd=$(printf '%s' "$input" | jq -r '.cwd // empty')

# Print the frontmatter (between the first two --- lines) of a definition file.
frontmatter() {
    awk 'NR == 1 && $0 != "---" { exit } /^---$/ { n++; if (n == 2) exit; next } n == 1' "$1"
}

definition=""
for dir in "${cwd:+$cwd/.claude/agents}" "$HOME/.claude/agents"; do
    [ -n "$dir" ] && [ -d "$dir" ] || continue
    if [ -f "$dir/$agent.md" ]; then
        definition="$dir/$agent.md"
        break
    fi
    for file in "$dir"/*.md; do
        [ -f "$file" ] || continue
        if frontmatter "$file" | grep -qx "name: *$agent"; then
            definition="$file"
            break 2
        fi
    done
done
[ -n "$definition" ] || exit 0

refused=""
for field in model effort; do
    passed=$(printf '%s' "$input" | jq -r --arg f "$field" '.tool_input[$f] // empty')
    [ -n "$passed" ] || continue
    defined=$(frontmatter "$definition" | sed -n "s/^$field: *//p" | head -n 1)
    if [ -n "$defined" ]; then
        refused="$refused $field ($defined in the definition, $passed passed)"
    fi
done

if [ -n "$refused" ]; then
    echo "Agent '$agent' sets its own${refused} in $definition. Omit those parameters and call it again." >&2
    exit 2
fi
exit 0
