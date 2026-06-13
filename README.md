# dotfiles

My personal Mac config — shell, editor, terminal. Pull this on a new machine, run
`install.sh`, and have the same setup everywhere.

## What's in here

| Where in repo            | Where it links to              | What it is                       |
| ------------------------ | ------------------------------ | -------------------------------- |
| `home/.zshrc`            | `~/.zshrc`                     | zsh + oh-my-zsh + powerlevel10k  |
| `home/.p10k.zsh`         | `~/.p10k.zsh`                  | Powerlevel10k prompt config      |
| `home/.tmux.conf`        | `~/.tmux.conf`                 | tmux                             |
| `home/.gitconfig`        | `~/.gitconfig`                 | git user/options                 |
| `home/.bashrc`           | `~/.bashrc`                    | bash interactive                 |
| `home/.bash_profile`     | `~/.bash_profile`              | bash login                       |
| `home/.fzf.zsh`          | `~/.fzf.zsh`                   | fzf key bindings (zsh)           |
| `home/.fzf.bash`         | `~/.fzf.bash`                  | fzf key bindings (bash)          |
| `config/nvim/`           | `~/.config/nvim/`              | Neovim (LazyVim)                 |
| `config/ghostty/`        | `~/.config/ghostty/`           | Ghostty terminal                 |
| `Brewfile`               | n/a                            | CLI tools to install via `brew bundle` |

### Tools installed by the Brewfile

- **Shell / editor:** zsh, tmux, neovim, fzf, git, eza, xh
- **Languages:** go, node (npm) — latest
- **Kubernetes core:** kubectl, helm, kustomize, k9s, kubetail, kubectx (gives `kubectx` + `kubens`)
- **GitOps:** argocd
- **Local clusters:** kind, k3d, minikube
- **Ops / debug:** velero, kubeshark, tilt
- **Cilium / Hubble:** cilium-cli, hubble
- **Talos:** talosctl
- **VPN into clusters:** kubevpn
- **MinIO:** mc
- **Terminal:** Ghostty (cask) + CaskaydiaMono Nerd Font

`.zshrc` loads completions for these guarded by `command -v`, so a machine
missing any of them still opens a shell cleanly. `kc` → `kubectx`, `kn` →
`kubens`.

### What's NOT in the repo (machine-local)

Kubeconfigs and cluster credentials never leave the machine. The following
stay on each Mac and have to be set up there:

- `~/.kube/` — kubeconfigs (your `config_all` is sourced by `.zshrc` if present)
- `~/.config/argocd/` — argocd login tokens
- `~/.talos/` — talosconfig
- `~/.kubevpn/`, `~/.minikube/` — machine state

## Bootstrap a new Mac

```bash
# 1. Install Xcode CLI tools + Homebrew
xcode-select --install
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# 2. Install all CLI tools from the Brewfile (zsh, tmux, nvim, fzf,
#    plus the full Kubernetes toolkit)
git clone https://github.com/rezNetDevOps/dotfiles.git ~/dotfiles
brew bundle --file=~/dotfiles/Brewfile
# (Ghostty is in the Brewfile above. If you also want iTerm2/kitty:)
# brew install --cask iterm2 kitty

# 3. oh-my-zsh + powerlevel10k
sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
git clone --depth=1 https://github.com/romkatv/powerlevel10k.git \
  "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/themes/powerlevel10k"
git clone https://github.com/zsh-users/zsh-autosuggestions \
  "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/zsh-autosuggestions"
git clone https://github.com/zsh-users/zsh-completions \
  "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/zsh-completions"
git clone https://github.com/zsh-users/zsh-syntax-highlighting.git \
  "$HOME/zsh-syntax-highlighting"

# 4. Run the installer (symlinks files from the repo into $HOME)
cd ~/dotfiles
./install.sh

# 5. Open a new shell.
```

## install.sh

```
./install.sh             # symlink everything + install latest Go and Node/npm
./install.sh --no-tools  # symlink only, skip the Go/Node install
./install.sh --dry-run   # print what it would do
./install.sh --force     # overwrite existing symlinks without backup
```

Existing files at the target path are backed up to `<path>.bak.<timestamp>`
on first run. Re-running is safe — already-correct symlinks are left alone.

By default `install.sh` also installs developer tools:

- **macOS** → `brew install go node` for the languages; the full CLI/Kubernetes
  toolkit comes from `brew bundle --file=Brewfile`.
- **Linux / WSL** → latest Go into `/usr/local/go` (matching the `PATH` set in
  `.zshrc`) and Node/npm into `/usr/local`. **On Debian/Ubuntu it also installs
  the whole Kubernetes + CLI toolkit automatically** (see below). These steps
  use `sudo` and need `curl`; version/`command -v` checks make them idempotent.

## Linux / WSL

The same repo bootstraps a Linux box (including WSL):

```bash
git clone https://github.com/rezNetDevOps/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh             # symlinks + Go/Node + (on Debian/Ubuntu) the toolkit
```

### Debian/Ubuntu toolkit

On a Debian-like host (detected via `/etc/debian_version` / `apt-get`),
`install.sh` installs the same tools the Brewfile gives macOS, from each
project's official Linux artifact into `/usr/local/bin`:

- **apt:** zsh, tmux, git, fzf, curl, unzip, ca-certificates, tar
- **kubectl** (dl.k8s.io stable), **helm**, **kustomize**, **k9s**,
  **kubetail**, **kubectx** + **kubens**
- **argocd**, **kind**, **k3d**, **minikube**
- **velero**, **kubeshark**, **tilt**
- **cilium**, **hubble**, **talosctl**, **mc**
- **eza**, **xh**, **neovim** (into `/opt/nvim`, symlinked onto `PATH`)

GUI casks (Ghostty, the Nerd Font) are macOS-only and skipped on Linux — install
the Nerd Font on the Windows side for WSL (see below).

<details>
<summary>Install a single tool by hand (same sources install.sh uses)</summary>

```bash
ARCH=amd64   # or arm64

# kubectl
curl -fsSLO "https://dl.k8s.io/release/$(curl -fsSL https://dl.k8s.io/release/stable.txt)/bin/linux/$ARCH/kubectl"
sudo install -m0755 kubectl /usr/local/bin/kubectl

# kubectx + kubens (standalone scripts)
sudo curl -fsSL -o /usr/local/bin/kubectx https://raw.githubusercontent.com/ahmetb/kubectx/master/kubectx
sudo curl -fsSL -o /usr/local/bin/kubens  https://raw.githubusercontent.com/ahmetb/kubectx/master/kubens
sudo chmod +x /usr/local/bin/kubectx /usr/local/bin/kubens

# k9s (tarball)
curl -fsSL "https://github.com/derailed/k9s/releases/latest/download/k9s_Linux_${ARCH}.tar.gz" | tar -xz k9s
sudo install -m0755 k9s /usr/local/bin/k9s

# helm / k3d / tilt / talosctl (upstream installers)
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
curl -fsSL https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash
curl -fsSL https://raw.githubusercontent.com/tilt-dev/tilt/master/scripts/install.sh | bash
curl -fsSL https://talos.dev/install | sh

# kind / argocd / minikube / mc (single binaries)
sudo curl -fsSL -o /usr/local/bin/kind     "https://github.com/kubernetes-sigs/kind/releases/latest/download/kind-linux-${ARCH}"
sudo curl -fsSL -o /usr/local/bin/argocd   "https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-${ARCH}"
sudo curl -fsSL -o /usr/local/bin/minikube "https://storage.googleapis.com/minikube/releases/latest/minikube-linux-${ARCH}"
sudo curl -fsSL -o /usr/local/bin/mc       "https://dl.min.io/client/mc/release/linux-${ARCH}/mc"
sudo chmod +x /usr/local/bin/{kind,argocd,minikube,mc}
```

</details>

### Fixing `?`/box icons in WSL

The glyphs in the p10k prompt, `eza` and LazyVim are **Nerd Font** characters.
WSL renders with the *Windows* terminal's font, so the font has to be installed
and selected on the Windows side — nothing inside WSL fixes it.

1. **Install a Nerd Font on Windows.** Same family as the Brewfile uses —
   [CaskaydiaMono Nerd Font](https://github.com/ryanoasis/nerd-fonts/releases/latest)
   (download `CascadiaMono.zip`, select all `.ttf`, right-click → *Install for
   all users*).
2. **Point the terminal at it:**
   - **Windows Terminal:** Settings → your WSL profile → *Appearance* →
     Font face → `CaskaydiaMono Nerd Font`. Or in `settings.json`:
     ```json
     { "profiles": { "defaults": { "font": { "face": "CaskaydiaMono Nerd Font" } } } }
     ```
   - **VS Code integrated terminal:** set
     `"terminal.integrated.fontFamily": "CaskaydiaMono Nerd Font"`.
3. Restart the terminal. If the prompt still looks off, run `p10k configure`
   and pick the "Nerd Font" answers (it only renders correctly once the font
   above is in place).

## Secrets

**Secrets are not in this repo.** `~/.zshrc` sources `~/.zshrc.local` at the
end if it exists. `install.sh` seeds `~/.zshrc.local` from
`home/.zshrc.local.example` on first run. Put per-machine env vars and
credentials there — it's gitignored.

## Updating

```bash
cd ~/dotfiles
# edit files in home/ or config/
git add -p && git commit -m "describe the change"
git push
```

On other machines: `git pull` — symlinks point into the repo, so the change
takes effect immediately.
