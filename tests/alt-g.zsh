#!/usr/bin/env zsh
# Intercept accept-line: never execute pty or access the clipboard.
setopt err_exit
cd "${0:A:h}/.."
source dotfiles/.addons-zsh/aliass/clipso.zsh
fail() { print -u2 -- "$*"; exit 1; }
zle() { [[ "$1" == accept-line ]] || fail 'unexpected widget'; }
_sandbox=$(mktemp -d)
trap 'rm -rf -- "$_sandbox"' EXIT
mkdir "$_sandbox/with space"
export TMPDIR="$_sandbox/with space"
BUFFER=$'printf "hello\\n"\nprintf "world\\n"'
_original=$BUFFER
_wrap_clipso
_parts=(${(z)BUFFER})
[[ $_parts[1] == pty && $_parts[2] == run && $#_parts == 3 ]] || fail 'wrong invocation'
_script=${(Q)_parts[3]}
[[ -f $_script ]] || fail 'temporary script missing'
[[ "$(cat -- "$_script")" == $'#!/usr/bin/env bash\n'"$_original" ]] || fail 'command changed'
if _clipso_zshaddhistory "$BUFFER"; then fail 'wrapper leaked to history'; fi
_clipso_zshaddhistory 'printf hello'
BUFFER=''
_wrap_clipso || true
[[ -z $BUFFER ]] || fail 'empty buffer changed'
print 'PASS: Alt+G routes to pty, quotes paths, preserves command and filters history'
