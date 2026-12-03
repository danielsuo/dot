if [[ "$OSTYPE" == "darwin"* ]]; then
  if [[ -x /opt/homebrew/bin/brew ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  elif [[ -x /usr/local/bin/brew ]]; then
    eval "$(/usr/local/bin/brew shellenv)"
  elif (( $+commands[brew] )); then
    eval "$(brew shellenv)"
  fi
elif [[ "$OSTYPE" == "linux-gnu"* ]]; then
  if [[ -x "$HOME/.linuxbrew/bin/brew" ]]; then
    eval "$("$HOME/.linuxbrew/bin/brew" shellenv)"
  elif [[ -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then
    eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
  fi
fi

# Re-prepend user bins after macOS /etc/zprofile path_helper and brew shellenv
# so uv-managed Python (~/.local/bin) and rustup (~/.cargo/bin) stay first.
typeset -U path PATH
export PATH="$HOME/.config/impromptu/bin:$HOME/.local/bin:${CARGO_HOME:-$HOME/.cargo}/bin:$HOME/.elan/bin:$PATH"
