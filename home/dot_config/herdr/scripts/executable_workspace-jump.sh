#!/usr/bin/env bash
# Project entry point (replaces sesh): focus the workspace for the picked path, create it if absent.
# One list: open workspaces (marked with their agent status) first, by recency, then
# recently opened, then zoxide and ghq. ctrl-g lists GitHub repositories that are not cloned yet.
# When the query matches nothing, the list offers `+ clone <query>` and `+ create <query>` instead.
#
# Duplicates are judged by path, not label (~/work/api and ~/oss/api share a basename).
# A workspace object has no cwd, so the path is stamped into the ws_root metadata token at
# creation time and looked up from there. A pane's cwd is only a fallback because cd moves it.
# Tokens live only in the running server, and workspaces created outside this picker have none.
# Those are matched by the cwd of their first pane (the one the workspace was created in), and
# the token is stamped then so later lookups use it again.
# No `set -e` here: failures are handled explicitly below instead.
set -uo pipefail

SELF="$(printf %q "$0")"
# Glyph per agent status, so color is never the only signal. ANSI colors follow the terminal's
# kanagawa palette. idle and done are both "ready for input" in herdr's docs, so they share one.
# The status legend sits on a footer line of its own, so the border label (keys and count) stays
# short enough for the list half of the popup.
STATUS_LEGEND=$'\e[32m●\e[0m ready  \e[33m◐\e[0m working  \e[31m◉\e[0m blocked  \e[2m○\e[0m none'
LEGEND='enter go   → panes   ^g github   ^x close'
GITHUB_LEGEND='enter clone   ← back'
PANE_LEGEND='enter go   ^x close   ← back'
SHELLS='["zsh","bash","sh","fish"]'
PREVIEW_WINDOW='right,45%,border-left'
CURRENT_MARK='  (current)'

# fzf callbacks. They run as `$0 --on-*` and talk to the picker through WSJ_STATE:
# `list` is the full list, `plus` exists while the clone/create rows are shown.
# The rows replace the list with search disabled, so any query shows them; the next keystroke
# restores the list and lets the search decide again.
# `panes` holds the workspace path while the list shows that workspace's panes instead.
on_result() {
  if [[ -e $WSJ_STATE/panes ]]; then
    echo "change-border-label: $PANE_LEGEND   $FZF_MATCH_COUNT panes "
    return
  fi
  if [[ -e $WSJ_STATE/github ]]; then
    echo "change-border-label: $GITHUB_LEGEND   $FZF_MATCH_COUNT repos "
    return
  fi
  if [[ -e $WSJ_STATE/plus ]]; then
    echo "change-border-label: $LEGEND   0 projects "
    return
  fi
  if ((FZF_MATCH_COUNT == 0)) && [[ -n $FZF_QUERY ]]; then
    touch "$WSJ_STATE/plus"
    echo "disable-search+reload:$SELF --plus"
    return
  fi
  echo "change-border-label: $LEGEND   $FZF_MATCH_COUNT projects "
}

on_change() {
  [[ -e $WSJ_STATE/plus ]] || return 0
  rm -f "$WSJ_STATE/plus"
  echo "enable-search+reload:cat $(printf %q "$WSJ_STATE/list")"
}

plus_rows() {
  local q
  read -r q <<<"$FZF_QUERY"
  printf ' \t+ clone %s\tget\t%s\n \t+ create %s\tcreate\t%s\n' "$q" "$q" "$q" "$q"
}

# ctrl-x closes the pane or the open workspace under the cursor; other rows do nothing.
# Only a busy target gets a prompt, which needs the terminal: execute, not execute-silent.
on_close() {
  local glyph kind p
  IFS=$'\t' read -r glyph _ kind p <<<"$1"
  case "$kind" in
  pane | agent) close_pane "$p" ;;
  open) [[ -z ${glyph// /} ]] || close_workspace "$p" ;;
  esac
}

# $1 is pane or workspace, $2 its id, $3 whether to ask first, $4 the command that reloads the list.
# The reload goes last in the colon form, so a ")" in a path cannot cut it short.
close_action() {
  local id
  id="$(printf %q "$2")"
  if (($3)); then
    echo "execute($SELF --confirm-close $1 $id)+reload:$4"
    return
  fi
  echo "execute-silent(herdr $1 close $id >/dev/null)+reload:$4"
}

# The workspace is found through ws_roots, the same lookup that marks the row as open.
close_workspace() {
  local ws ask=0
  ws="$(ws_roots | awk -F'\t' -v p="$1" '$3 == p { print $1 "\t" $4; exit }')"
  [[ -n $ws ]] || return 0
  [[ ${ws#*$'\t'} == working ]] && ask=1
  close_action workspace "${ws%%$'\t'*}" "$ask" "$SELF --list"
}

# Read at the keypress, not from the list: an agent may have started working since.
# `stale` makes ← rebuild the workspace list, which may still name what was closed.
close_pane() {
  local status ask=1 busy prog
  status="$(herdr agent list |
    jq -r --arg p "$1" '.result.agents[]? | select(.pane_id == $p) | .agent_status // "unknown"')"
  case "$status" in
  idle | done) ask=0 ;;
  '')
    set_program "$1"
    ask=$busy
    ;;
  esac
  touch "$WSJ_STATE/stale"
  close_action pane "$1" "$ask" "$SELF --panes $(printf %q "$(<"$WSJ_STATE/panes")")"
}

# → on an open workspace swaps the list for its panes; ← brings the workspaces back.
# Anywhere else the arrows keep moving the query cursor.
on_right() {
  local glyph label p
  IFS=$'\t' read -r glyph label _ p <<<"$1"
  if [[ -e $WSJ_STATE/panes || -z ${glyph// /} ]]; then
    echo forward-char
    return
  fi
  printf '%s\n' "$p" >"$WSJ_STATE/panes"
  read -r label _ <<<"$label"
  echo "change-prompt($label > )+clear-query+change-preview-window(hidden)+reload:$SELF --panes $(printf %q "$p")"
}

# ctrl-g swaps whatever the list shows for the GitHub repositories.
on_github() {
  rm -f "$WSJ_STATE/panes" "$WSJ_STATE/plus"
  touch "$WSJ_STATE/github"
  echo "enable-search+change-prompt(github > )+clear-query+change-preview-window(hidden)+change-border-label( fetching from GitHub... )+reload:$SELF --github"
}

on_left() {
  if [[ ! -e $WSJ_STATE/panes && ! -e $WSJ_STATE/github ]]; then
    echo backward-char
    return
  fi
  local source
  source="cat $(printf %q "$WSJ_STATE/list")"
  [[ -e $WSJ_STATE/stale ]] && source="$SELF --list"
  rm -f "$WSJ_STATE/panes" "$WSJ_STATE/github" "$WSJ_STATE/stale"
  echo "change-prompt(workspace > )+clear-query+change-preview-window($PREVIEW_WINDOW)+reload:$source"
}

confirm_close() {
  local key
  if [[ $1 == workspace ]]; then
    printf 'The agent in this workspace is working. Close it anyway? [y/N] '
  else
    printf 'This pane is busy. Close it anyway? [y/N] '
  fi
  read -rsn1 key
  [[ $key == y ]] || return 0
  herdr "$1" close "$2" >/dev/null
}

case "${1:-}" in
--on-result) on_result; exit ;;
--on-change) on_change; exit ;;
--on-right) on_right "$2"; exit ;;
--on-left) on_left; exit ;;
--on-github) on_github; exit ;;
--confirm-close) confirm_close "$2" "$3"; exit ;;
--plus) plus_rows; exit ;;
# The preview runs on every cursor move, so it reads the cache before any of the setup below.
--preview)
  [[ $2 == open ]] || exit 0
  awk -F'\t' -v p="$3" '$1 == p { print $2 " " $3; n++ }
    END { if (!n) print "\033[2mnot open\033[0m" }' "$WSJ_STATE/agents.tsv"
  exit
  ;;
esac

for cmd in zoxide fzf jq ghq herdr; do
  command -v "$cmd" >/dev/null || { echo "required command not found: $cmd" >&2; exit 1; }
done

# `ghq root` and `ghq list` cost ~65 ms each. The root comes from git config instead, and the
# repo list from a cache that a background job refreshes on every launch for the next one.
GHQ_ROOT="$(git config --get ghq.root)"
GHQ_ROOT="${GHQ_ROOT/#\~/$HOME}"
[[ -n $GHQ_ROOT ]] || GHQ_ROOT="$(ghq root)"
GHQ_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/herdr/ghq-list"

ghq_list() {
  [[ -s $GHQ_CACHE ]] && { cat "$GHQ_CACHE"; return; }
  mkdir -p "${GHQ_CACHE%/*}"
  ghq list -p | tee "$GHQ_CACHE"
}

# Ignores SIGHUP so closing the popup does not kill the refresh halfway.
refresh_ghq_cache() {
  local tmp
  trap '' HUP
  mkdir -p "${GHQ_CACHE%/*}"
  tmp="$(mktemp)" || return 0
  ghq list -p >"$tmp" && mv "$tmp" "$GHQ_CACHE"
}
# zoxide exposes no last-access time, and its score is rank (cumulative hits) x a recency multiplier,
# which cancels out within a session and degrades to frequency order. Track "recently opened" here.
MRU_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/herdr/workspace-mru"
MRU_MAX=50

# The popup closes the instant the command exits — give the user time to read the error.
fail() {
  printf '\n%s\n\nPress any key to continue...' "$1" >&2
  read -rsn1
}


# Sets g instead of printing it: a $(glyph) subshell per row costs a fork, and the list has
# hundreds of rows.
set_glyph() {
  case "$1" in
  ' ') g=' ' ;;
  blocked) g=$'\e[31m◉\e[0m' ;;
  working) g=$'\e[33m◐\e[0m' ;;
  idle | done) g=$'\e[32m●\e[0m' ;;
  *) g=$'\e[2m○\e[0m' ;;
  esac
}

# Sets wt to where the agent works: "main" for the main checkout, "⎇ <name>" for a linked
# worktree (its git dir differs from the common one), empty outside git.
set_worktree() {
  local top gd cd
  wt=''
  { read -r top && read -r gd && read -r cd; } < <(git -C "$1" rev-parse --path-format=absolute \
    --show-toplevel --git-dir --git-common-dir 2>/dev/null) || return 0
  if [[ $gd == "$cd" ]]; then
    wt='main  '
  else
    wt=$'\e[36m⎇ '"${top##*/}"$'\e[0m  '
  fi
}

# Sets g and info to the glyph and the description of an agent row.
set_agent_info() {
  local status="$1" tab="$2" role="$3" wt
  set_glyph "$status"
  set_worktree "$4"
  # role is set by ~/.claude/hooks/agent-role.sh.
  [[ $role == - ]] && role='' || role=$'\e[35m'"$role"$'\e[0m  '
  info="$tab  $role$wt"$'\e[2m'"$5"$'\e[0m'
}

# Writes WSJ_STATE/agents.tsv, "<root>\t<glyph>\t<tab>  <role>  <worktree>  <dim title>\t<pane_id>" per agent, so the
# preview only reads a file instead of querying herdr on every cursor move.
# An open workspace without agents gets one "no agents" row with pane "-". The title is the task
# Claude Code writes into its terminal title. Runs after ws_roots has stamped ws_root everywhere.
# ponytail: a snapshot taken when the list is built; it goes stale while the popup stays open.
write_agent_cache() {
  local rows root status tab title pane cwd role g info
  rows="$(jq -rn --argjson w "$(herdr workspace list)" --argjson a "$(herdr agent list)" '
    $w.result.workspaces[]? | select(.tokens.ws_root) | .tokens.ws_root as $r | .workspace_id as $id
    | [$a.result.agents[]? | select(.workspace_id == $id)] as $ag
    | if $ag == [] then [$r, "-", "-", "-", "-", "-", "-"] else
        $ag[] | [$r, .agent_status // "unknown", (.tab_id | split(":")[1]),
                 (.terminal_title_stripped // .agent // "-"), .pane_id, (.cwd // "-"), (.tokens.role // "-")]
      end
    | @tsv')" || return 0
  while IFS=$'\t' read -r root status tab title pane cwd role; do
    [[ -n $root ]] || continue
    if [[ $pane == - ]]; then
      printf '%s\t \t\e[2mno agents\e[0m\t-\n' "$root"
      continue
    fi
    set_agent_info "$status" "$tab" "$role" "$cwd" "$title"
    printf '%s\t%s\t%s\t%s\n' "$root" "$g" "$info" "$pane"
  done <<<"$rows" >"$WSJ_STATE/agents.tsv"
}

# Sets prog to the program in the foreground of pane $1, and busy to 1 unless only a shell runs.
# A pane that cannot be inspected counts as busy, so closing it asks first.
set_program() {
  local out
  out="$(herdr pane process-info --pane "$1" | jq -r --argjson shells "$SHELLS" '
    .result.process_info | .foreground_process_group_id as $pg
    | [.foreground_processes[]? | {pid, name: (.argv0 // .name // "?" | sub(".*/"; "") | ltrimstr("-"))}] as $all
    | [$all[] | select(.name as $n | $shells | index($n) | not)] as $other
    | if $all == [] then "1\t?"
      elif $other == [] then "0\t\($all[0].name)"
      else "1\t\(([$other[] | select(.pid == $pg)] + $other)[0].name)" end')"
  busy=1 prog='?'
  [[ -n $out ]] && IFS=$'\t' read -r busy prog <<<"$out"
}

# "<glyph>\t<description>\t<agent|pane>\t<pane_id>" for every pane of the workspace rooted at $1,
# in tab order. Queried live, so a closed pane is gone on the next reload.
list_panes() {
  local ids rows kind status tab title pane cwd role g info busy prog
  ids="$(ws_roots | awk -F'\t' -v p="$1" '$3 == p { print $1 }')"
  rows="$(jq -rn --arg ids "$ids" --argjson t "$(herdr tab list)" \
    --argjson p "$(herdr pane list)" --argjson a "$(herdr agent list)" '
    ($ids | split("\n")) as $ws
    | (reduce ($a.result.agents[]?) as $x ({}; .[$x.pane_id] = $x)) as $agent
    | $t.result.tabs[]? | select(.workspace_id as $w | $ws | index($w)) | .tab_id as $tab
    | $p.result.panes[]? | select(.tab_id == $tab) | $agent[.pane_id] as $ag
    | [if $ag then "agent" else "pane" end, $ag.agent_status // "unknown", ($tab | split(":")[1]),
       ($ag.terminal_title_stripped // $ag.agent // "-"), .pane_id, ($ag.cwd // .cwd // "-"),
       ($ag.tokens.role // "-")]
    | @tsv')" || return 0
  while IFS=$'\t' read -r kind status tab title pane cwd role; do
    [[ -n $pane ]] || continue
    if [[ $kind == agent ]]; then
      set_agent_info "$status" "$tab" "$role" "$cwd" "$title"
    else
      set_program "$pane"
      g=' '
      info="$tab  $prog"
    fi
    printf '%s\t%s\t%s\t%s\n' "$g" "$info" "$kind" "$pane"
  done <<<"$rows"
}

# herdr has no CLI call that focuses a pane by id, so the last step goes over the socket.
focus_pane() {
  local ws tab reply
  IFS=$'\t' read -r ws tab < <(herdr pane get "$1" | jq -r '.result.pane | [.workspace_id, .tab_id] | @tsv')
  [[ -n $tab ]] || return 1
  herdr workspace focus "$ws" >/dev/null && herdr tab focus "$tab" >/dev/null || return 1
  reply="$(printf '{"id":"workspace-jump","method":"pane.focus","params":{"pane_id":"%s"}}\n' "$1" |
    nc -U "$HERDR_SOCKET_PATH")"
  [[ $reply == *'"result"'* ]]
}

# "<glyph>\t<label> <dim path>\t<kind>\t<absolute path>". The glyph has a field of its own so the
# search (--nth=2) never matches it. ghq entries shrink to owner/repo —
# ~/.ghq/github.com/ is noise repeated on every row; the path stays searchable.
render() {
  local status="$1" p="$2" mark="${3:-}" shown g
  set_glyph "$status"
  case "$p" in
  "$GHQ_ROOT"/*) shown="${p#"$GHQ_ROOT"/}"; shown="${shown#*/}" ;;
  "$HOME") shown='~' ;;
  "$HOME"/*) shown="~${p#"$HOME"}" ;;
  *) shown="$p" ;;
  esac
  printf '%s\t%-20s \e[2m%s%s\e[0m\topen\t%s\n' "$g" "${p##*/}" "$shown" "$mark" "$p"
}

# "<workspace_id>\t<focused>\t<root>\t<agent_status>" for every open workspace whose root is known.
ws_roots() {
  local rows id focused by root status
  # Every field is non-empty: read collapses adjacent tabs, which would shift an empty one away.
  rows="$(jq -rn --argjson w "$(herdr workspace list)" --argjson p "$(herdr pane list)" '
    (reduce ($p.result.panes[]?) as $x ({}; .[$x.workspace_id] //= $x.cwd)) as $cwd
    | $w.result.workspaces[]?
    | (.agent_status // "unknown") as $st
    | if .tokens.ws_root then [.workspace_id, .focused, "token", .tokens.ws_root, $st]
      elif $cwd[.workspace_id] then [.workspace_id, .focused, "cwd", $cwd[.workspace_id], $st]
      else empty end
    | @tsv')" || return 0
  while IFS=$'\t' read -r id focused by root status; do
    [[ -n $root ]] || continue
    if [[ $by == cwd ]]; then
      root="$(cd "$root" 2>/dev/null && pwd -P)" || continue
      herdr workspace report-metadata "$id" \
        --source workspace-jump --token "ws_root=$root" >/dev/null || true
    fi
    printf '%s\t%s\t%s\t%s\n' "$id" "$focused" "$root" "$status"
  done <<<"$rows"
}

# GitHub repositories the user can access (own, organization and collaborator), archived ones and
# cloned ones left out, newest push first. Fetched only on ctrl-g because it takes
# seconds. Clones outside ghq (a dotfiles repo, say) are found by the origin of the paths visited.
list_github() {
  local repos cloned p r
  if ! repos="$(gh api --paginate 'user/repos?sort=pushed&per_page=100' \
    --jq '.[] | select(.archived | not) | .full_name' 2>/dev/null)"; then
    printf ' \tfetching from GitHub failed, check gh auth status\tnone\t-\n'
    return
  fi
  cloned="$({ cat "$MRU_FILE"; zoxide query -l; } 2>/dev/null | grep -v "^$GHQ_ROOT/" |
    while IFS= read -r p; do git -C "$p" remote get-url origin 2>/dev/null; done |
    sed -nE 's#\.git$##; s#^.*github\.com[:/]([^/]+/[^/]+)$#\1#p')"
  grep -vixF -f <(printf '%s\n' "$cloned") <<<"$repos" |
    while IFS= read -r r; do
      if [[ -n $r && ! -d $GHQ_ROOT/github.com/$r ]]; then
        printf ' \t%-20s \e[2m%s\e[0m\tget\t%s\n' "${r##*/}" "$r" "$r"
      fi
    done
}

# The current workspace closes the open group, marked, so its agents show in the preview too.
# fzf shows rows as they stream in and cannot start the cursor below a row that has not arrived,
# so the top row stays "the last place you were", which behaves like alt-tab.
build_list() {
  local ws cur open
  ws="$(ws_roots)"
  write_agent_cache
  cur="$(awk -F'\t' '$2 == "true" { print $3 }' <<<"$ws")"
  open="$(awk -F'\t' '$2 == "false" { print $4 "\t" $3 }' <<<"$ws")"
  {
    # Open workspaces in MRU order; open ones never opened through here follow in sidebar order.
    [[ -n $open ]] && {
      [[ -f $MRU_FILE ]] && awk -F'\t' 'NR == FNR { st[$2] = $1; next } $0 in st { print st[$0] "\t" $0 }' \
        <(printf '%s\n' "$open") "$MRU_FILE"
      printf '%s\n' "$open"
    }
    awk -F'\t' '$2 == "true" { print $4 "\t" $3 }' <<<"$ws"
    { [[ -f $MRU_FILE ]] && cat "$MRU_FILE"; zoxide query -l; ghq_list; } | sed 's/^/ \t/'
  } | awk -F'\t' '$2 != "" && !seen[$2]++ { print; fflush() }' |
    while IFS=$'\t' read -r status p; do
      [[ -d $p ]] || continue
      if [[ $p == "$cur" ]]; then
        render "$status" "$p" "$CURRENT_MARK"
      else
        render "$status" "$p"
      fi
    done
}

mru_add() {
  local tmp
  mkdir -p "${MRU_FILE%/*}"
  tmp="$(mktemp)" || return 0
  # pipefail caveat: the group must exit 0 for the mv to run. A false [[ -f ]], or grep returning
  # 0 lines (everything filtered out by -v), must not be counted as failure.
  {
    printf '%s\n' "$1"
    [[ -f $MRU_FILE ]] && { grep -vxF "$1" "$MRU_FILE" || true; }
    :
  } | head -n "$MRU_MAX" >"$tmp" && mv "$tmp" "$MRU_FILE"
}

# The zoxide hook only sees cd. Opening a workspace is not a cd, so bump the score manually
# to keep frecency ranking "recently opened workspaces". Only call this once the workspace is open,
# so a path that failed to open does not climb the list.
mark_opened() {
  zoxide add "$1"
  mru_add "$1"
}

open_workspace() {
  local sel="$1" target existing id label
  [[ -d $sel ]] || { fail "no such path: $sel"; return 1; }
  # On macOS /tmp is a link to /private/tmp, so normalize to the resolved absolute path.
  target="$(cd "$sel" && pwd -P)"

  existing="$(ws_roots | awk -F'\t' -v p="$target" '$3 == p { print $1; exit }')"

  if [[ -n $existing ]]; then
    herdr workspace focus "$existing" >/dev/null
    mark_opened "$target"
    return 0
  fi

  # ghq repos are labelled owner/repo, like the dim path in render(), so same-named repos stay
  # apart in the sidebar. Other paths have no owner, so they keep the basename.
  label="${target##*/}"
  [[ $target == "$GHQ_ROOT"/*/*/* ]] && { label="${target#"$GHQ_ROOT"/}"; label="${label#*/}"; }

  id="$(herdr workspace create --cwd "$target" --label "$label" --focus |
    jq -r '.result.workspace.workspace_id')"
  if [[ -z $id || $id == null ]]; then
    fail "workspace create failed: $target"
    return 1
  fi
  mark_opened "$target"
  # A failure here is harmless — entry already happened. Picking the same path again just duplicates.
  herdr workspace report-metadata "$id" \
    --source workspace-jump --token "ws_root=$target" >/dev/null || true
}

# Find where ghq get/create put things. A before/after set difference keeps URL-shaped queries safe;
# only the already-present case (get did nothing) falls through to the -e lookup.
ghq_run_and_open() {
  local action="$1" query="$2" before new
  before="$(ghq list -p | sort)"
  if ! ghq "$action" "$query"; then
    fail "ghq $action failed: $query"
    return 1
  fi
  new="$(comm -13 <(printf '%s\n' "$before") <(ghq list -p | sort) | head -n1)"
  [[ -n $new ]] || new="$(ghq list -p -e "$query" | head -n1)"
  [[ -n $new ]] || { fail "fetched, but could not locate the path: $query"; return 1; }
  open_workspace "$new"
}

# Callbacks that need ws_roots or build_list, so they run once those are defined.
# --list is the reload after ctrl-x. It rewrites the saved list too, so leaving the clone/create
# rows does not bring back the closed workspace.
case "${1:-}" in
--on-close) on_close "$2"; exit ;;
--list) build_list | tee "$WSJ_STATE/list"; exit ;;
--panes) list_panes "$2"; exit ;;
--github) list_github; exit ;;
esac

export WSJ_STATE
WSJ_STATE="$(mktemp -d)" || exit 1
trap 'rm -rf "$WSJ_STATE"' EXIT
refresh_ghq_cache </dev/null >/dev/null 2>&1 &

while true; do
  rm -f "$WSJ_STATE/plus" "$WSJ_STATE/panes" "$WSJ_STATE/github" "$WSJ_STATE/stale"
  # Streamed, so the popup opens at once and later rows (zoxide, ghq) fill in behind the first.
  sel="$(build_list | tee "$WSJ_STATE/list" | fzf \
    --delimiter='\t' --with-nth=1,2 --nth=2 --tabstop=2 --ansi \
    --tiebreak=index \
    --layout=reverse --info=hidden --prompt='workspace > ' \
    --border=bottom --border-label-pos=2:bottom --border-label=" $LEGEND " \
    --footer=" $STATUS_LEGEND" \
    --height=100% \
    --preview "$SELF --preview {3} {4}" --preview-window="$PREVIEW_WINDOW" \
    --bind "right:transform:$SELF --on-right {}" \
    --bind "left:transform:$SELF --on-left" \
    --bind "ctrl-g:transform:$SELF --on-github" \
    --bind "result:transform:$SELF --on-result" \
    --bind "change:transform:$SELF --on-change" \
    --bind "ctrl-x:transform:$SELF --on-close {}")"

  [[ -n $sel ]] || exit 0 # ESC
  IFS=$'\t' read -r _ _ kind arg <<<"$sel"
  case "$kind" in
  none) ;;
  open) open_workspace "$arg" && break ;;
  agent)
    herdr agent focus "$arg" >/dev/null && mark_opened "$(<"$WSJ_STATE/panes")" && break
    fail "agent focus failed: $arg"
    ;;
  pane)
    focus_pane "$arg" && mark_opened "$(<"$WSJ_STATE/panes")" && break
    fail "pane focus failed: $arg"
    ;;
  *) ghq_run_and_open "$kind" "$arg" && break ;;
  esac
done
