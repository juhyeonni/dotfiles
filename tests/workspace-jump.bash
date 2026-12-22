#!/usr/bin/env bash
# Tests for home/dot_config/herdr/scripts/executable_workspace-jump.sh against a fake HOME and
# fake herdr, fzf, nc, gh, ghq and zoxide.
# Run: bash tests/workspace-jump.bash

repo="$(cd "$(dirname "$0")/.." && pwd -P)"
script="$repo/home/dot_config/herdr/scripts/executable_workspace-jump.sh"
tmp="$(mktemp -d)"
tmp="$(cd "$tmp" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT

# Resolve jq before HOME moves: a mise shim would install it again under the fake HOME.
jq_bin="$( { command -v mise >/dev/null && mise which jq 2>/dev/null; } || command -v jq)"

export HOME="$tmp/home" FAKE="$tmp/fake" WSJ_STATE="$tmp/state"
export XDG_CACHE_HOME="$tmp/cache" XDG_STATE_HOME="$tmp/xdg-state" HERDR_SOCKET_PATH="$tmp/herdr.sock"
unset XDG_CONFIG_HOME GIT_DIR
mkdir -p "$HOME" "$tmp/bin"
printf '[ghq]\n\troot = %s/ghq\n' "$tmp" >"$HOME/.gitconfig"
ln -s "$jq_bin" "$tmp/bin/jq"

cat >"$tmp/bin/herdr" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$FAKE/calls"
edit() { jq "$2" "$FAKE/$1.json" >"$FAKE/$1.new" && mv "$FAKE/$1.new" "$FAKE/$1.json"; }
case "$1 $2" in
'workspace list' | 'tab list' | 'pane list' | 'agent list') cat "$FAKE/$1s.json" ;;
'workspace close') edit workspaces "del(.result.workspaces[] | select(.workspace_id == \"$3\"))" ;;
'workspace create') echo '{"result":{"workspace":{"workspace_id":"new"}}}' ;;
'pane get') jq "{result:{pane:(.result.panes[] | select(.pane_id == \"$3\"))}}" "$FAKE/panes.json" ;;
'pane process-info') cat "$FAKE/proc/$4.json" 2>/dev/null ;;
'pane close')
  edit panes "del(.result.panes[] | select(.pane_id == \"$3\"))"
  edit agents "del(.result.agents[] | select(.pane_id == \"$3\"))"
  # herdr drops a workspace with its last pane.
  edit workspaces ".result.workspaces |= map(select(.workspace_id as \$w |
    \$p[0].result.panes | any(.workspace_id == \$w)))" 2>/dev/null ||
    { jq --slurpfile p "$FAKE/panes.json" '.result.workspaces |= map(select(.workspace_id as $w |
      $p[0].result.panes | any(.workspace_id == $w)))' "$FAKE/workspaces.json" >"$FAKE/workspaces.new" &&
      mv "$FAKE/workspaces.new" "$FAKE/workspaces.json"; }
  ;;
esac
EOF
cat >"$tmp/bin/fzf" <<'EOF'
#!/usr/bin/env bash
cat >"$FAKE/fzf-input"
[[ -n ${FZF_PICK:-} ]] && grep -F -- "$FZF_PICK" "$FAKE/fzf-input" | head -n1
EOF
cat >"$tmp/bin/nc" <<'EOF'
#!/usr/bin/env bash
cat >>"$FAKE/nc"
echo '{"id":"x","result":{}}'
EOF
# Lines of gh-repos are "owner/name" or "owner/name archived"; --jq is applied as gh would.
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$FAKE/gh-calls"
[[ -e $FAKE/gh-fail ]] && { echo 'not logged in' >&2; exit 1; }
while (($#)); do
  [[ $1 == --jq ]] && { filter="$2"; break; }
  shift
done
jq -Rn '[inputs | split(" ") | {full_name: .[0], archived: (.[1] == "archived")}]' <"$FAKE/gh-repos" |
  jq -r "$filter"
EOF
cat >"$tmp/bin/ghq" <<'EOF'
#!/usr/bin/env bash
root="$(git config --get ghq.root)"
case "$1" in
root) echo "$root" ;;
list)
  if [[ ${3:-} == -e ]]; then echo "$root/github.com/$4"
  else find "$root" -mindepth 3 -maxdepth 3 -type d 2>/dev/null; fi ;;
get)
  echo "get $2" >>"$FAKE/ghq-calls"
  mkdir -p "$root/github.com/$2" ;;
esac
EOF
cat >"$tmp/bin/zoxide" <<'EOF'
#!/usr/bin/env bash
[[ $1 == query ]] && cat "$FAKE/zoxide" 2>/dev/null
exit 0
EOF
chmod +x "$tmp/bin"/*
export PATH="$tmp/bin:$PATH"

proj="$tmp/proj"

# One workspace w1 rooted at $proj: tab 1 holds an agent and a shell, tab 2 an editor.
reset() {
  rm -rf "$FAKE" "$WSJ_STATE" "$XDG_CACHE_HOME" "$XDG_STATE_HOME" "$tmp/ghq"
  mkdir -p "$FAKE/proc" "$WSJ_STATE" "$proj" "$tmp/ghq"
  : >"$FAKE/calls"
  printf '%s\n' "$proj" >"$WSJ_STATE/panes"
  : >"$FAKE/gh-repos"
  cat >"$FAKE/workspaces.json" <<EOF
{"result":{"workspaces":[{"workspace_id":"w1","focused":false,"agent_status":"idle","tokens":{"ws_root":"$proj"}}]}}
EOF
  echo '{"result":{"tabs":[{"tab_id":"w1:t1","workspace_id":"w1"},{"tab_id":"w1:t2","workspace_id":"w1"}]}}' >"$FAKE/tabs.json"
  cat >"$FAKE/panes.json" <<EOF
{"result":{"panes":[
  {"pane_id":"w1:p3","tab_id":"w1:t2","workspace_id":"w1","cwd":"$proj"},
  {"pane_id":"w1:p1","tab_id":"w1:t1","workspace_id":"w1","cwd":"$proj"},
  {"pane_id":"w1:p2","tab_id":"w1:t1","workspace_id":"w1","cwd":"$proj"}]}}
EOF
  agent idle
  proc w1:p2 /bin/zsh
  proc w1:p3 nvim
}
agent() {
  cat >"$FAKE/agents.json" <<EOF
{"result":{"agents":[{"pane_id":"w1:p1","tab_id":"w1:t1","workspace_id":"w1","agent":"claude","agent_status":"$1","terminal_title_stripped":"fix the bug","cwd":"$proj"}]}}
EOF
}
proc() {
  cat >"$FAKE/proc/$1.json" <<EOF
{"result":{"process_info":{"shell_pid":1,"foreground_process_group_id":2,"foreground_processes":[{"pid":2,"argv0":"$2"}]}}}
EOF
}

fails=0
fail() {
  printf 'FAIL %s\n  %s\n' "$1" "$2"
  ((fails++))
}
has() { [[ $3 == *"$2"* ]] || fail "$1" "missing [$2] in: $3"; }
lacks() { [[ $3 != *"$2"* ]] || fail "$1" "unexpected [$2] in: $3"; }
plain() { sed $'s/\e\\[[0-9;]*m//g'; }
# Waits for the script's background jobs, which outlive it.
settle() { sleep 0.5; }

panes() { bash "$script" --panes "$proj" | plain; }

# AC1
reset
out="$(panes)"
has 'AC1 agent' 'fix the bug' "$out"
has 'AC1 shell' 'zsh' "$out"
has 'AC1 editor' 'nvim' "$out"
order="$(awk -F'\t' '{ printf "%s ", $4 }' <<<"$out")"
[[ $order == 'w1:p1 w1:p2 w1:p3 ' ]] || fail 'AC1 order' "$order"

# AC5
reset
printf '%s\n' "$proj" >"$FAKE/zoxide"
cat >"$tmp/bin/fzf.pick-pane" <<EOF
#!/usr/bin/env bash
cat >/dev/null
[[ -e "$tmp/picked" ]] && exit 0
touch "$tmp/picked"
printf '%s\n' "$proj" >"\$WSJ_STATE/panes"
printf ' \tt1  zsh\tpane\tw1:p2\n'
EOF
chmod +x "$tmp/bin/fzf.pick-pane"
mkdir -p "$tmp/pick" && ln -sf "$tmp/bin/fzf.pick-pane" "$tmp/pick/fzf"
PATH="$tmp/pick:$PATH" timeout 10 bash "$script" >/dev/null 2>&1 </dev/null
settle
has 'AC5 tab' 'tab focus w1:t1' "$(cat "$FAKE/calls")"
has 'AC5 pane' '"method":"pane.focus","params":{"pane_id":"w1:p2"}' "$(cat "$FAKE/nc" 2>/dev/null)"

closes() { bash "$script" --on-close "$1"; }
pane_row() { printf ' \tt1  x\t%s\t%s' "$1" "$2"; }
calls() { cat "$FAKE/calls"; }

# AC2
reset
panes >/dev/null
printf '%s\n' "$proj" >"$WSJ_STATE/panes"
out="$(closes "$(pane_row pane w1:p2)")"
has 'AC2 idle shell' 'execute-silent(herdr pane close w1:p2' "$out"
lacks 'AC2 idle shell prompt' 'confirm' "$out"
out="$(closes "$(pane_row pane w1:p3)")"
has 'AC2 editor' '--confirm-close pane w1:p3' "$out"
rm "$FAKE/proc/w1:p3.json"
has 'AC2 unknown program' '--confirm-close pane w1:p3' "$(closes "$(pane_row pane w1:p3)")"

# AC3
for s in working blocked; do
  reset
  agent "$s"
  has "AC3 $s" '--confirm-close pane w1:p1' "$(closes "$(pane_row agent w1:p1)")"
done
for s in idle 'done'; do
  reset
  agent "$s"
  has "AC3 $s" 'execute-silent(herdr pane close w1:p1' "$(closes "$(pane_row agent w1:p1)")"
done
reset
echo n | bash "$script" --confirm-close pane w1:p1 >/dev/null
lacks 'AC3 answer n' 'pane close' "$(calls)"
echo y | bash "$script" --confirm-close pane w1:p1 >/dev/null
has 'AC3 answer y' 'pane close w1:p1' "$(calls)"

# AC4
reset
herdr pane close w1:p2
out="$(panes)"
lacks 'AC4 closed pane' 'w1:p2' "$out"
has 'AC4 other pane' 'w1:p3' "$out"
has 'AC4 workspace stays' "$proj" "$(bash "$script" --list)"
printf '%s\n' "$proj" >"$WSJ_STATE/panes"
has 'AC4 reload' '--panes' "$(closes "$(pane_row pane w1:p3)")"
has 'AC4 back rebuilds' '--list' "$(bash "$script" --on-left)"
herdr pane close w1:p1
herdr pane close w1:p3
lacks 'AC4 last pane' "open"$'\t'"$proj" "$(bash "$script" --list)"

# AC11
ws_row() { printf '\033[32mo\033[0m\tproj\topen\t%s' "$proj"; }
reset
out="$(closes "$(ws_row)")"
has 'AC11 idle' 'execute-silent(herdr workspace close w1' "$out"
jq '.result.workspaces[0].agent_status = "working"' "$FAKE/workspaces.json" >"$FAKE/w" && mv "$FAKE/w" "$FAKE/workspaces.json"
has 'AC11 working' '--confirm-close workspace w1' "$(closes "$(ws_row)")"

github() { bash "$script" --github | plain; }

# AC6: nothing is fetched until asked, and the answer leaves out cloned and archived repositories.
reset
mkdir -p "$tmp/ghq/github.com/me/cloned" "$tmp/dots"
git -C "$tmp/dots" init -q 2>/dev/null
git -C "$tmp/dots" remote add origin git@github.com:me/dots.git 2>/dev/null
printf '%s\n' "$tmp/dots" >"$FAKE/zoxide"
printf '%s\n' me/fresh me/cloned me/dots 'me/old archived' org/tool >"$FAKE/gh-repos"
bash "$script" </dev/null >/dev/null 2>&1
settle
lacks 'AC6 main list' 'me/fresh' "$(bash "$script" --list | plain)"
[[ ! -e $FAKE/gh-calls ]] || fail 'AC6 fetched unasked' "$(cat "$FAKE/gh-calls")"
has 'AC6 ctrl-g' '--github' "$(bash "$script" --on-github)"
has 'AC6 back' 'change-prompt(workspace > )' "$(bash "$script" --on-left)"
out="$(github)"
has 'AC6 uncloned' $'get\tme/fresh' "$out"
has 'AC6 organization' $'get\torg/tool' "$out"
lacks 'AC6 cloned under ghq' 'me/cloned' "$out"
lacks 'AC6 cloned elsewhere' 'me/dots' "$out"
lacks 'AC6 archived' 'me/old' "$out"

# AC7
reset
echo me/fresh >"$FAKE/gh-repos"
cat >"$tmp/bin/fzf.pick-repo" <<'EOF'
#!/usr/bin/env bash
cat >/dev/null
printf ' \tfresh\tget\tme/fresh\n'
EOF
chmod +x "$tmp/bin/fzf.pick-repo"
ln -sf "$tmp/bin/fzf.pick-repo" "$tmp/pick/fzf"
PATH="$tmp/pick:$PATH" timeout 10 bash "$script" >/dev/null 2>&1 </dev/null
has 'AC7 get' 'get me/fresh' "$(cat "$FAKE/ghq-calls" 2>/dev/null)"
has 'AC7 open' "workspace create --cwd $tmp/ghq/github.com/me/fresh" "$(calls)"

# AC8
reset
touch "$FAKE/gh-fail"
out="$(bash "$script" --github 2>&1 | plain)"
has 'AC8 message' 'fetching from GitHub failed' "$out"
lacks 'AC8 raw error' 'not logged in' "$out"

if ((fails)); then
  echo "$fails failed"
  exit 1
fi
echo 'all passed'
