#!/bin/sh
# ccstatusline version: 2.2.34
# Claude Code's statusLine runs ~/.bun/bin/ccstatusline (see dot_claude/private_settings.json).
# `bunx ccstatusline@latest` re-resolves the package on every render and costs ~0.75s, so the
# package is installed globally at a pinned version instead. chezmoi reruns this script only when
# its content changes: bump the version in the comment above and in the command below to update.
set -e

if ! command -v bun >/dev/null 2>&1; then
	echo "bun is not installed; the Claude Code status line will not render." >&2
	echo "Install it from https://bun.sh, then run chezmoi apply again." >&2
	exit 0
fi
bun add -g ccstatusline@2.2.34
