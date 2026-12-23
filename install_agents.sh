#!/bin/bash
# Install the `rci` command and the rci-jobs agent skill on this machine.
# Claude Code reads ~/.claude/skills; Codex and Gemini CLI read ~/.agents/skills.
set -euo pipefail
SKILL="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/skills/rci-jobs"

mkdir -p ~/.local/bin ~/.claude/skills ~/.agents/skills
ln -sfn "$SKILL/rci" ~/.local/bin/rci
ln -sfn "$SKILL" ~/.claude/skills/rci-jobs
ln -sfn "$SKILL" ~/.agents/skills/rci-jobs
echo "Installed rci -> ~/.local/bin/rci and the rci-jobs skill for Claude, Codex and Gemini."
command -v rci >/dev/null || echo "NOTE: add ~/.local/bin to PATH."
