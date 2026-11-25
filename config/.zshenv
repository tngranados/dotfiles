# Sourced by every zsh, including scripts: keep it to cheap exports

export DOTFILES="${DOTFILES:-$HOME/dotfiles}"

# Homebrew isn't on PATH yet here, so EDITOR can't be detected with `hash`
export EDITOR=nvim

# XDG Base Directory Specification
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_DATA_HOME="$HOME/.local/share"
export XDG_STATE_HOME="$HOME/.local/state"
export XDG_CACHE_HOME="$HOME/.cache"

# Non-interactive shells never run `mise activate`, so they need the shims to get project runtimes
typeset -U path
path=("$XDG_DATA_HOME/mise/shims" $path)

if [[ -n $AGENT_SHELL ]]; then
  # The agent already inherits a full PATH; /etc/zprofile's path_helper would put /usr/bin ahead of the shims
  [[ -o interactive ]] || setopt no_global_rcs

  # 1Password's agent socket needs GUI approval to sign; the launchd agent holds the commit signing key
  if [[ $SSH_AUTH_SOCK == *1password* ]] && launchd_ssh_sock=$(launchctl getenv SSH_AUTH_SOCK) && [[ -S $launchd_ssh_sock ]]; then
    export SSH_AUTH_SOCK=$launchd_ssh_sock
  fi
  unset launchd_ssh_sock
fi
