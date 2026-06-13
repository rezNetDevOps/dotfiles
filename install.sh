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
  if is_debian; then
    debian_toolkit
  else
    say "non-Debian Linux: install the CLI toolkit manually (see README)"
  fi
}

is_debian() { [ -f /etc/debian_version ] || command -v apt-get >/dev/null 2>&1; }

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
  local json want nodearch
  # Capture the (large) index fully first; piping curl straight into `grep -m1`
  # makes curl exit 23 (SIGPIPE) under `set -o pipefail` when grep closes early.
  json="$(curl -fsSL 'https://nodejs.org/dist/index.json' 2>/dev/null)" \
    || { say "skip Node: couldn't reach nodejs.org"; return; }
  want="$(grep -m1 -o '"version":"v[0-9.]*"' <<<"$json" | grep -o 'v[0-9][0-9.]*')"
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

# ----------------------------------------------------------------------------
# Debian/Ubuntu CLI toolkit — the same tools the Brewfile installs on macOS,
# fetched from each project's official Linux artifact into /usr/local/bin.
# Already-present tools are skipped, so re-running is cheap.
# ----------------------------------------------------------------------------

# bin_install <name> <url> — download a single executable to /usr/local/bin.
bin_install() {
  local name="$1" url="$2" tmp
  command -v "$name" >/dev/null 2>&1 && { say "ok: $name present"; return; }
  if [ $DRY_RUN -eq 1 ]; then say "would install $name"; return; fi
  tmp="$(mktemp -d)"
  if curl -fsSL "$url" -o "$tmp/$name"; then
    sudo install -m 0755 "$tmp/$name" "/usr/local/bin/$name"
    say "installed: $name"
  else
    say "skip $name: download failed"
  fi
  rm -rf "$tmp"
}

# tar_install <name> <url> — download a .tar.gz, find the <name> binary, install it.
tar_install() {
  local name="$1" url="$2" tmp found
  command -v "$name" >/dev/null 2>&1 && { say "ok: $name present"; return; }
  if [ $DRY_RUN -eq 1 ]; then say "would install $name"; return; fi
  tmp="$(mktemp -d)"
  if curl -fsSL "$url" -o "$tmp/a.tgz" && tar -C "$tmp" -xzf "$tmp/a.tgz"; then
    found="$(find "$tmp" -type f -name "$name" | head -n1)"
    if [ -n "$found" ]; then
      sudo install -m 0755 "$found" "/usr/local/bin/$name"
      say "installed: $name"
    else
      say "skip $name: binary not found in archive"
    fi
  else
    say "skip $name: download/extract failed"
  fi
  rm -rf "$tmp"
}

# script_install <name> <url> [interpreter] — pipe an upstream installer to a shell.
script_install() {
  local name="$1" url="$2" sh="${3:-bash}"
  command -v "$name" >/dev/null 2>&1 && { say "ok: $name present"; return; }
  if [ $DRY_RUN -eq 1 ]; then say "would install $name (upstream installer)"; return; fi
  if curl -fsSL "$url" | "$sh" >/dev/null 2>&1; then
    say "installed: $name"
  else
    say "skip $name: installer failed"
  fi
}

# gh_latest_tag <owner/repo> — newest release tag (e.g. v1.18.1) via the GitHub API.
# Captures the response first so curl can't trip pipefail with SIGPIPE (exit 23).
gh_latest_tag() {
  local json
  json="$(curl -fsSL "https://api.github.com/repos/$1/releases/latest" 2>/dev/null)" || return 0
  grep -m1 '"tag_name"' <<<"$json" | grep -o 'v[0-9][0-9.]*' || true
}

debian_toolkit() {
  header "Debian toolkit (Kubernetes + CLI tools)"

  local arch rustarch nvimarch
  case "$ARCH" in
    x86_64|amd64)  arch=amd64; rustarch=x86_64;  nvimarch=x86_64 ;;
    aarch64|arm64) arch=arm64; rustarch=aarch64; nvimarch=arm64  ;;
    *) say "skip toolkit: unsupported arch '$ARCH'"; return ;;
  esac

  # Prime sudo once so the per-tool installs below don't each prompt.
  [ $DRY_RUN -eq 1 ] || sudo -v || true

  # Base packages straight from apt.
  if [ $DRY_RUN -eq 1 ]; then
    say "would apt-get install zsh tmux git fzf curl unzip ca-certificates tar"
  else
    say "apt-get install base packages (zsh, tmux, git, fzf, curl, unzip, ...)"
    sudo apt-get update -qq && \
      sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
        zsh tmux git fzf curl unzip ca-certificates tar >/dev/null \
      || say "warning: apt base install had problems"
  fi

  # kubectl — pinned to the current stable release channel.
  if command -v kubectl >/dev/null 2>&1; then
    say "ok: kubectl present"
  else
    local kver; kver="$(curl -fsSL https://dl.k8s.io/release/stable.txt 2>/dev/null)"
    if [ -n "$kver" ]; then
      bin_install kubectl "https://dl.k8s.io/release/${kver}/bin/linux/${arch}/kubectl"
    else
      say "skip kubectl: couldn't fetch stable version"
    fi
  fi

  # Single static binaries.
  bin_install kind      "https://github.com/kubernetes-sigs/kind/releases/latest/download/kind-linux-${arch}"
  bin_install argocd    "https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-${arch}"
  bin_install minikube  "https://storage.googleapis.com/minikube/releases/latest/minikube-linux-${arch}"
  bin_install mc        "https://dl.min.io/client/mc/release/linux-${arch}/mc"
  bin_install kubeshark "https://github.com/kubeshark/kubeshark/releases/latest/download/kubeshark_linux_${arch}"
  bin_install kubetail  "https://raw.githubusercontent.com/johanhaleby/kubetail/master/kubetail"
  bin_install kubectx   "https://raw.githubusercontent.com/ahmetb/kubectx/master/kubectx"
  bin_install kubens    "https://raw.githubusercontent.com/ahmetb/kubectx/master/kubens"

  # Binaries shipped inside a tarball.
  tar_install k9s    "https://github.com/derailed/k9s/releases/latest/download/k9s_Linux_${arch}.tar.gz"
  tar_install eza    "https://github.com/eza-community/eza/releases/latest/download/eza_${rustarch}-unknown-linux-gnu.tar.gz"
  tar_install cilium "https://github.com/cilium/cilium-cli/releases/latest/download/cilium-linux-${arch}.tar.gz"
  tar_install hubble "https://github.com/cilium/hubble/releases/latest/download/hubble-linux-${arch}.tar.gz"

  # Versioned release assets (resolve the tag first).
  local vtag xtag
  vtag="$(gh_latest_tag vmware-tanzu/velero)"
  [ -n "$vtag" ] && tar_install velero \
    "https://github.com/vmware-tanzu/velero/releases/download/${vtag}/velero-${vtag}-linux-${arch}.tar.gz" \
    || say "skip velero: couldn't resolve latest tag"
  xtag="$(gh_latest_tag ducaale/xh)"
  [ -n "$xtag" ] && tar_install xh \
    "https://github.com/ducaale/xh/releases/download/${xtag}/xh-${xtag}-${rustarch}-unknown-linux-musl.tar.gz" \
    || say "skip xh: couldn't resolve latest tag"

  # Upstream installer scripts (they place binaries in /usr/local/bin themselves).
  script_install helm     "https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3"
  script_install k3d      "https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh"
  script_install tilt     "https://raw.githubusercontent.com/tilt-dev/tilt/master/scripts/install.sh"
  script_install talosctl "https://talos.dev/install" sh

  # Neovim ships a runtime dir alongside the binary -> install to /opt + symlink.
  install_neovim "$nvimarch"
  # kustomize's installer drops ./kustomize in the CWD -> stage in a tmp dir.
  install_kustomize

  say "GUI casks (ghostty, nerd font) are macOS-only — skipped on Linux"
}

# Neovim: extract the release tarball to /opt/nvim, symlink the binary onto PATH.
install_neovim() {
  local nvimarch="$1" tmp dir
  command -v nvim >/dev/null 2>&1 && { say "ok: nvim present"; return; }
  if [ $DRY_RUN -eq 1 ]; then say "would install neovim -> /opt/nvim"; return; fi
  tmp="$(mktemp -d)"
  if curl -fsSL "https://github.com/neovim/neovim/releases/latest/download/nvim-linux-${nvimarch}.tar.gz" -o "$tmp/nvim.tgz" \
       && tar -C "$tmp" -xzf "$tmp/nvim.tgz"; then
    dir="$(find "$tmp" -maxdepth 1 -type d -name 'nvim-linux-*' | head -n1)"
    sudo rm -rf /opt/nvim
    sudo mv "$dir" /opt/nvim
    sudo ln -sf /opt/nvim/bin/nvim /usr/local/bin/nvim
    say "installed: $(/usr/local/bin/nvim --version | head -n1)"
  else
    say "skip neovim: download failed"
  fi
  rm -rf "$tmp"
}

# kustomize: the official installer writes ./kustomize into the working dir.
install_kustomize() {
  local tmp
  command -v kustomize >/dev/null 2>&1 && { say "ok: kustomize present"; return; }
  if [ $DRY_RUN -eq 1 ]; then say "would install kustomize"; return; fi
  tmp="$(mktemp -d)"
  if ( cd "$tmp" && curl -fsSL https://raw.githubusercontent.com/kubernetes-sigs/kustomize/master/hack/install_kustomize.sh | bash >/dev/null 2>&1 ) \
       && [ -x "$tmp/kustomize" ]; then
    sudo install -m 0755 "$tmp/kustomize" /usr/local/bin/kustomize
    say "installed: kustomize"
  else
    say "skip kustomize: installer failed"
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
