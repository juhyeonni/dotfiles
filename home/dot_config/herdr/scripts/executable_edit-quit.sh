#!/bin/zsh
# Quit the herdr session this runs in. Bound to the workspace-close key in the "edit" session
# (edit.toml.tmpl): that session has a single workspace, and herdr would otherwise answer closing
# it with a fresh blank one. open-in-nvim drops the stopped session's saved layout on its next run.
session=${HERDR_SESSION:-edit}
# The Ghostty window command runs herdr with a bare PATH, so use the binary herdr reports.
herdr=${HERDR_BIN_PATH:-$HOME/.local/bin/herdr}

read -k1 "?Close the $session session and quit herdr? [y/N] "
[[ $REPLY == [yY] ]] || exit 0

$herdr session stop $session
