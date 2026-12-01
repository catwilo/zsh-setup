# functions.zsh — shell functions (all platforms)

# py: activate venv, run .py
py(){
  emulate -L zsh
  . ~/.env/bin/activate
  python "$1"
  deactivate
}

# wpy: activate venv, run .py in watch loop
wpy(){
  emulate -L zsh
  . ~/.env/bin/activate
  watch -n1 "python \"$1\""
  deactivate
}

# pvi: activate venv, edit .py
pvi(){
  emulate -L zsh
  . ~/.env/bin/activate
  nvim "$1"
  deactivate
}

# Store custom aliases outside the managed dotfiles.
alia(){
  emulate -L zsh -o extendedglob
  (( $# >= 2 )) || { print -u2 "uso: alia NAME CMD"; return 2; }
  local name=$1 reply command_text file tmp
  shift
  [[ $name == [a-zA-Z0-9_.:-]## && $name != -* ]] || return 2
  if (( ${+aliases[$name]} )); then
    read 'reply?Sobreescribir? [y/N] ' && [[ $reply == [Yy] ]] || return 0
  fi
  file="${XDG_CONFIG_HOME:-$HOME/.config}/zsh/aliases.zsh"
  mkdir -p "${file:h}" || return
  tmp=$(mktemp "${file}.XXXXXX") || return
  local -a quoted
  quoted=("${(@q)@}")
  command_text="${(j: :)quoted}"
  if {
    if [[ -f $file ]]; then
      awk -v prefix="alias $name=" 'index($0, prefix) != 1' "$file"
    fi &&
    print -r -- "alias $name=${(qq)command_text}"
  } > "$tmp" && mv -f "$tmp" "$file"; then
    alias "$name=$command_text"
  else
    rm -f "$tmp"
    return 1
  fi
}

# hist_rotate: roll histfile when full
hist_rotate(){
  local hist_file=$HISTFILE
  local hist_lines
  hist_lines=$(wc -l < "$hist_file")
  (( hist_lines >= HIST_MAX - 10 )) && echo "historial casi lleno"
  (( hist_lines < HIST_MAX )) && return
  local ts archive_dir
  ts=$(date +%y%m%d_%H%M)
  archive_dir="${XDG_STATE_HOME:-$HOME/.local/state}/zsh/history-archive"
  mkdir -p "$archive_dir"
  mv "$hist_file" "$archive_dir/${ts}.bak"
  : > "$hist_file"
}

preexec(){
  # HISTORY_IGNORE-compatible filter. zsh's native HISTORY_IGNORE does not
  # fire here because this hook writes to the histfile directly. Mirror the
  # patterns that would otherwise be dropped, so wrapper calls never reach
  # the histfile.
  [[ "$1" == "pty run "* ]] && { hist_rotate; return; }
  [[ "$1" == "clipso run /"*   ]] && { hist_rotate; return; }
  [[ "$1" == "clipso write "*  ]] && { hist_rotate; return; }
  [[ "$1" == "clipso paste"    ]] && { hist_rotate; return; }
  grep -qxF -- "$1" "$HISTFILE" || echo "$1" >> "$HISTFILE"
  hist_rotate
}

# byorun: run an interactive command in a temporary Byobu pane.
byorun(){
  emulate -L zsh
  (( $# )) || { print -u2 "usage: byorun command [args...]"; return 2; }
  command -v tmux >/dev/null || { print -u2 "byorun: tmux is required"; return 127; }

  local target pane log runner pane_command session
  if [[ -n ${TMUX:-} && -n ${TMUX_PANE:-} ]]; then
    target=$TMUX_PANE
  else
    target=$(tmux list-clients -f '#{!m:byorun-*,#{session_name}}' \
      -F '#{session_name}:#{window_index}' 2>/dev/null | head -n 1)
  fi

  if [[ -z $target ]]; then
    command -v byobu-tmux >/dev/null || { print -u2 "byorun: byobu-tmux is required"; return 127; }
    command -v alacritty >/dev/null || { print -u2 "byorun: alacritty is required"; return 127; }
  fi

  mkdir -p "$HOME/.local/tmp" || return
  log=$(mktemp "$HOME/.local/tmp/byorun.XXXXXX.log") || return
  runner='
    log=$1
    shift
    tmux set-option -p -t "$TMUX_PANE" remain-on-exit off 2>>"$log" || exit 1
    tmux pipe-pane -t "$TMUX_PANE" "cat >> ${(qq)log}" 2>>"$log" || exit 1
    "$@"
    result=$?
    printf "\n[byorun] exit=%s\n" "$result"
    exit "$result"
  '
  # A single shell argument keeps a literal semicolon out of tmux's parser.
  local -a args=(zsh -fc "$runner" byorun "$log" "$@")
  pane_command="exec ${(j: :)${(@qq)args}}"

  if [[ -n $target ]]; then
    pane=$(tmux split-window -h -t "$target" -c "$PWD" -P -F '#{pane_id}' "$pane_command") || return
    print -r -- "byorun: command in pane $pane; log: $log"
    return
  fi

  session="byorun-$$-$RANDOM"
  print -r -- "byorun: opening Alacritty for $session; log: $log"
  alacritty --title "$session" --command byobu-tmux new-session -s "$session" -c "$PWD" "$pane_command"
}
