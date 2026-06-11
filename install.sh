#!/usr/bin/env bash
# install.sh — symlink dotfiles into $HOME and install core dev tools.
#
# Safe to run repeatedly. Existing files are backed up to <path>.bak
# (only on the FIRST run — subsequent runs replace stale symlinks in place).
# By default it also installs the latest Go and Node.js/npm (macOS via
# Homebrew, Linux via the official tarballs). Pass --no-tools to skip that.
#
# Usage:
#   ./install.sh             # symlink dotfiles + install Go and Node/npm
#   ./install.sh --no-tools  # only symlink dotfiles, skip the tool install
#   ./install.sh --force     # overwrite existing symlinks without prompting
#   ./install.sh --dry-run   # print what would happen, change nothing

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=0
FORCE=0
NO_TOOLS=0
OS="$(uname -s)"
ARCH="$(uname -m)"

for arg in "$@"; do
  case "$arg" in
    --dry-run)  DRY_RUN=1 ;;
    --force)    FORCE=1 ;;
    --no-tools) NO_TOOLS=1 ;;
    -h|--help)
      sed -n '2,13p' "$0"; exit 0 ;;
    *) echo "Unknown flag: $arg" >&2; exit 2 ;;
  esac
done

say()    { printf '  %s\n' "$*"; }
header() { printf '\n\033[1m%s\033[0m\n' "$*"; }

# link <source-in-repo> <target-in-home>
link() {
  local src="$1" dst="$2"

  if [ ! -e "$src" ]; then
    say "skip (missing in repo): $src"
    return
  fi

  # If the destination is already the correct symlink, do nothing.
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    say "ok:   $dst"
    return
  fi

  # If something else is there, back it up (unless it's a stale symlink and --force).
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    if [ -L "$dst" ] && [ $FORCE -eq 1 ]; then
      [ $DRY_RUN -eq 1 ] || rm "$dst"
      say "replace symlink: $dst"
    else
      local bak="${dst}.bak.$(date +%Y%m%d%H%M%S)"
      [ $DRY_RUN -eq 1 ] || mv "$dst" "$bak"
      say "backup: $dst -> $bak"
    fi
  fi

  [ $DRY_RUN -eq 1 ] || { mkdir -p "$(dirname "$dst")"; ln -s "$src" "$dst"; }
  say "link: $dst -> $src"
}

# install_tools — install the latest Go and Node.js/npm for the current OS.
install_tools() {
  case "$OS" in
    Darwin) tools_macos ;;
    Linux)  tools_linux ;;
    *)      say "skip: unsupported OS '$OS' — install Go and Node manually" ;;
  esac
}

# macOS: Homebrew gives the latest Go and Node (with npm), no sudo needed.
tools_macos() {
  if ! command -v brew >/dev/null 2>&1; then
    say "skip: Homebrew not found — install it, then re-run (or pass --no-tools)"
    return
  fi
  if [ $DRY_RUN -eq 1 ]; then
    say "would run: brew install go node"
    return
  fi
  say "brew install go node"
  brew install go node || { say "brew install failed"; return; }
  say "go:   $(go version 2>/dev/null || echo 'not on PATH')"
  say "node: $(node --version 2>/dev/null) / npm $(npm --version 2>/dev/null)"
}

tools_linux() {
  install_go_tarball
  install_node_tarball
}

# Latest Go from go.dev, unpacked to /usr/local/go (matches the PATH in .zshrc).
install_go_tarball() {
  local want goarch
  want="$(curl -fsSL 'https://go.dev/VERSION?m=text' 2>/dev/null | head -n1)" \
    || { say "skip Go: couldn't reach go.dev"; return; }
  [ -n "$want" ] || { say "skip Go: empty version from go.dev"; return; }

  if command -v go >/dev/null 2>&1 && [ "$(go version | awk '{print $3}')" = "$want" ]; then
    say "ok: Go $want already installed"
    return
  fi

  case "$ARCH" in
    x86_64|amd64)  goarch=amd64 ;;
    aarch64|arm64) goarch=arm64 ;;
    *) say "skip Go: unsupported arch '$ARCH'"; return ;;
  esac

  if [ $DRY_RUN -eq 1 ]; then
    say "would install Go $want (linux-$goarch) -> /usr/local/go"
    return
  fi

  local tmp; tmp="$(mktemp -d)"
  say "downloading Go $want (linux-$goarch)"
  if curl -fsSL "https://go.dev/dl/${want}.linux-${goarch}.tar.gz" -o "$tmp/go.tar.gz"; then
    sudo rm -rf /usr/local/go
    sudo tar -C /usr/local -xzf "$tmp/go.tar.gz"
    say "installed: $(/usr/local/go/bin/go version)"
  else
    say "skip Go: download failed"
  fi
  rm -rf "$tmp"
}

# Latest Node.js from nodejs.org, unpacked into /usr/local (node + npm on PATH).
install_node_tarball() {
  local want nodearch
  want="$(curl -fsSL 'https://nodejs.org/dist/index.json' 2>/dev/null \
            | grep -m1 -o '"version":"v[0-9.]*"' | grep -o 'v[0-9][0-9.]*')" \
    || { say "skip Node: couldn't reach nodejs.org"; return; }
  [ -n "$want" ] || { say "skip Node: couldn't parse latest version"; return; }

  if command -v node >/dev/null 2>&1 && [ "$(node --version)" = "$want" ]; then
    say "ok: Node $want already installed"
    return
  fi

  case "$ARCH" in
    x86_64|amd64)  nodearch=x64 ;;
    aarch64|arm64) nodearch=arm64 ;;
    *) say "skip Node: unsupported arch '$ARCH'"; return ;;
  esac

  if [ $DRY_RUN -eq 1 ]; then
    say "would install Node $want (linux-$nodearch) -> /usr/local"
    return
  fi

  local tmp; tmp="$(mktemp -d)"
  say "downloading Node $want (linux-$nodearch)"
  if curl -fsSL "https://nodejs.org/dist/${want}/node-${want}-linux-${nodearch}.tar.gz" -o "$tmp/node.tar.gz"; then
    # --strip-components=1 merges node's bin/ lib/ include/ share/ into /usr/local
    sudo tar -C /usr/local --strip-components=1 -xzf "$tmp/node.tar.gz"
    say "installed: node $(/usr/local/bin/node --version) / npm $(/usr/local/bin/npm --version)"
  else
    say "skip Node: download failed"
  fi
  rm -rf "$tmp"
}

header "Linking home dotfiles"
for f in "$REPO"/home/.*; do
  name="$(basename "$f")"
  # skip ., .., and the local.example template
  case "$name" in
    .|..|.zshrc.local.example) continue ;;
  esac
  link "$f" "$HOME/$name"
done

header "Linking ~/.config entries"
mkdir -p "$HOME/.config"
for d in "$REPO"/config/*; do
  [ -e "$d" ] || continue
  link "$d" "$HOME/.config/$(basename "$d")"
done

header ".zshrc.local"
if [ ! -e "$HOME/.zshrc.local" ]; then
  if [ $DRY_RUN -eq 1 ]; then
    say "would create: $HOME/.zshrc.local (from .zshrc.local.example)"
  else
    cp "$REPO/home/.zshrc.local.example" "$HOME/.zshrc.local"
    say "created $HOME/.zshrc.local — fill in your secrets there"
  fi
else
  say "exists: $HOME/.zshrc.local (left untouched)"
fi

if [ $NO_TOOLS -eq 1 ]; then
  header "Dev tools"
  say "skipped (--no-tools)"
else
  header "Dev tools (latest Go + Node/npm)"
  install_tools
fi

header "Done"
say "Open a new shell or 'source ~/.zshrc' to pick up changes."
if [ $DRY_RUN -eq 1 ]; then
  say "(dry-run: no changes were made)"
fi
