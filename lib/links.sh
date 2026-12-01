# shellcheck shell=bash
# links.sh -- copy the canonical dotfiles from the repo into $HOME.
# Requires: core.sh (ok/info/err/step/warn/die), detect.sh ($PLATFORM).

# Merge directories and publish each file by rename on the same filesystem.
_link() (
  rel="$1"
  src="$SETUP_DIR/dotfiles/$rel"
  dst="$HOME/$rel"
  [ -e "$src" ] || { err "missing source: dotfiles/$rel"; exit 1; }
  if [ "$DRY_RUN" = 1 ]; then
    info "[dry] copy $rel"
    exit 0
  fi
  if [ -d "$src" ]; then
    [ ! -L "$dst" ] || { err "destination is a symlink: $dst"; exit 1; }
    mkdir -p "$dst" || exit 1
    for entry in "$src"/* "$src"/.[!.]* "$src"/..?*; do
      [ -e "$entry" ] || continue
      case "$entry" in *.bak|*.new) continue ;; esac
      _link "$rel/${entry##*/}" || exit 1
    done
    exit 0
  fi
  [ ! -d "$dst" ] || { err "destination is a directory: $dst"; exit 1; }
  mkdir -p "${dst%/*}" || exit 1
  tmp="$(mktemp -d "${dst%/*}/.link-tmp.XXXXXX")" || exit 1
  trap 'rm -rf "$tmp"' EXIT
  cp -pL "$src" "$tmp/file" && mv -f "$tmp/file" "$dst" || {
    err "failed: $rel"
    exit 1
  }
)

# link_dotfiles -- walk every dotfile the current platform needs and copy
# it into $HOME. Idempotent: re-running converges to the current tree.
# Called from install.sh after init_platform so $PLATFORM is set.
link_dotfiles() {
  step "Copying dotfiles to \$HOME"

  # Shared, every platform.
  _link .zshenv
  _link .zshrc
  _link .zprofile
  _link .gitconfig
  _link .vimrc
  _link .prettierrc
  local shared="$HOME/.addons-zsh/aliass/shared.zsh"
  local backup="$shared.pre-local-aliases"
  if [ "$DRY_RUN" != 1 ] && [ -f "$shared" ] && [ ! -e "$backup" ] &&
     ! cmp -s "$shared" "$SETUP_DIR/dotfiles/.addons-zsh/aliass/shared.zsh"; then
    cp -p "$shared" "$backup" || return 1
    info "Previous shared aliases saved to $backup"
  fi
  _link .addons-zsh/aliass

  # Config subdir present everywhere.
  _link .config/ranger

  # Suppress the login motd. Termux prints /data/data/com.termux/files/usr/etc/motd
  # on every login shell; byobu clears the screen when it paints its layout
  # and that motd is lost anyway. Instead, .zshrc shows the motd once per
  # tmux session (see "motd on first shell of a tmux session"). ~/.hushlogin
  # is the standard UNIX convention for "do not print the motd".
  run touch "$HOME/.hushlogin"
  ok ".hushlogin"

  # Install the configuration for explicit Byobu launches.
  if [ "$DRY_RUN" = 1 ] || command -v byobu >/dev/null 2>&1; then
    _link .config/byobu
  fi

  # Platform-specific.
  case "$PLATFORM" in
    termux)
      _link .termux
      run mkdir -p "$HOME/.cache/mpd"
      _link .config/mpd
      _link .config/ncmpcpp
      _link .config/starship.toml
      ;;
    debian)
      _link .xinitrc
      ;;
    macos)
      _link .config/alacritty
      ;;
  esac

  if [ "$DRY_RUN" != 1 ]; then
    ok "dotfiles installed ($PLATFORM)"
  fi
}
