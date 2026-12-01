#!/bin/sh
# install.sh — zsh environment setup entrypoint
# Usage: sh install.sh [--mpd] [--mac] [--dry-run]

set -e

SETUP_DIR="$(cd "$(dirname "$0")" && pwd)"

# ── Parse flags ──────────────────────────────────────────────────────────────
SETUP_MPD=0
SETUP_MAC=0
for _arg in "$@"; do
  case "$_arg" in
    --mpd)     SETUP_MPD=1 ;;
    --mac)     SETUP_MAC=1 ;;
    --dry-run) DRY_RUN=1   ;;
  esac
done
export DRY_RUN="${DRY_RUN:-0}"

# ── Source libs ──────────────────────────────────────────────────────────────
. "$SETUP_DIR/lib/core.sh"
. "$SETUP_DIR/lib/detect.sh"
. "$SETUP_DIR/lib/pkg.sh"
. "$SETUP_DIR/lib/plugins.sh"
. "$SETUP_DIR/lib/links.sh"

# ── Shell default ────────────────────────────────────────────────────────────
_set_default_shell() {
  step "Shell por defecto"
  local zsh_bin link_target
  zsh_bin="$(command -v zsh)"
  # $SHELL reflects the *running* process's shell, not what a NEW Termux
  # session will launch. Termux decides that via ~/.termux/shell, so the
  # real check must follow that symlink, not compare against $SHELL.
  link_target="$(readlink -f "$HOME/.termux/shell" 2>/dev/null || true)"
  if [ "$PLATFORM" = "termux" ] && [ "$link_target" = "$zsh_bin" ]; then
    ok "zsh ya es el shell activo"
    return 0
  elif [ "$PLATFORM" != "termux" ] && [ "$SHELL" = "$zsh_bin" ]; then
    ok "zsh ya es el shell activo"
    return 0
  fi
  case "$PLATFORM" in
    termux)
      run chsh -s zsh
      ok "Shell cambiado a zsh — reinicia la terminal"
      ;;
    debian)
      # chsh uses PAM and needs an interactive password prompt. In the
      # bootstrap context (installer driven by nodorin tools, stdout
      # redirected to a log) there is no usable tty, and it fails with
      # "chsh: PAM: Authentication failure". Print the command for the
      # user to run once instead of failing the install.
      info "chsh -s $zsh_bin  (run this once to set zsh as the default shell)"
      ;;
    macos)
      info "macOS: cambia shell con chsh manualmente si es necesario"
      ;;
  esac
}

# ── Main ─────────────────────────────────────────────────────────────────────
init_platform

# Ecosystem tools use "#!/usr/bin/env bash" -- refuse to install if bash
# is not available on this node, so every tool behaves consistently across
# platforms (Termux, Debian, macOS) instead of falling back to dash.
if ! command -v bash >/dev/null 2>&1; then
    printf 'FATAL: bash not found in PATH -- required by all ecosystem tools\n' >&2
    exit 1
fi

if [ "$PLATFORM" != macos ]; then
  pkg_install_file "$SETUP_DIR/packages/$PLATFORM.env"
fi

_install_starship() (
  tmp="$(mktemp)" || exit 1
  trap 'rm -f "$tmp"' EXIT
  curl -fsSL https://starship.rs/install.sh -o "$tmp" &&
    [ -s "$tmp" ] && sh -n "$tmp" && sh "$tmp" -y &&
    command -v starship >/dev/null
)
if [ "$PLATFORM" = debian ] && ! command -v starship >/dev/null 2>&1; then
  if [ "$DRY_RUN" = 1 ]; then
    info "[dry] install Starship"
  else
    _install_starship || die "Starship installation failed"
  fi
fi

install_plugins

link_dotfiles

if [ "$PLATFORM" = macos ]; then
  if [ "$SETUP_MAC" = 1 ]; then
    if [ "$DRY_RUN" = 1 ]; then
      info "[dry] bootstrap Nix and macOS packages"
    else
      bash -c 'set -eo pipefail; SETUP_DIR=$1; . "$SETUP_DIR/lib/core.sh"; . "$SETUP_DIR/lib/optional/mac/main.sh"; setup_mac' setup-mac "$SETUP_DIR"
    fi
  fi
fi

if [ "$DRY_RUN" = 1 ]; then
  info "[dry] configure default shell and skip plugin verification"
else
  _set_default_shell
  verify_plugins
fi

if [ "$SETUP_MPD" = "1" ]; then
  . "$SETUP_DIR/lib/optional/mpd/main.sh"
  setup_mpd
fi

if [ "$SETUP_MAC" = 1 ] && [ "$PLATFORM" != macos ]; then
  warn "--mac ignored: not macOS"
fi

step "Setup completo"
ok "Plataforma: $PLATFORM"
