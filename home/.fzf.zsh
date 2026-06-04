# Setup fzf
# ---------
if [[ "$OSTYPE" == darwin* ]]; then
  # --- macOS (Homebrew) — original behavior, unchanged ---
  if [[ ! "$PATH" == */opt/homebrew/opt/fzf/bin* ]]; then
    PATH="${PATH:+${PATH}:}/opt/homebrew/opt/fzf/bin"
  fi

  # Auto-completion
  [[ $- == *i* ]] && source "/opt/homebrew/opt/fzf/shell/completion.zsh" 2> /dev/null

  # Key bindings
  source "/opt/homebrew/opt/fzf/shell/key-bindings.zsh"
else
  # --- Linux / WSL ---
  # Prefer fzf's own shell integration when available (fzf >= 0.48).
  if command -v fzf >/dev/null 2>&1 && fzf --zsh >/dev/null 2>&1; then
    source <(fzf --zsh)
  else
    # Fall back to the scripts shipped by distro packages.
    for _f in \
      /usr/share/fzf/completion.zsh \
      /usr/share/doc/fzf/examples/completion.zsh; do
      [[ $- == *i* ]] && [ -f "$_f" ] && source "$_f" 2>/dev/null && break
    done
    for _f in \
      /usr/share/fzf/key-bindings.zsh \
      /usr/share/doc/fzf/examples/key-bindings.zsh; do
      [ -f "$_f" ] && source "$_f" 2>/dev/null && break
    done
    unset _f
  fi
fi
