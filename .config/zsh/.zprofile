if [[ "$OSTYPE" == "darwin"* ]]; then
  if [[ -x /opt/homebrew/bin/brew ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  elif [[ -x /usr/local/bin/brew ]]; then
    eval "$(/usr/local/bin/brew shellenv)"
  elif (( $+commands[brew] )); then
    eval "$(brew shellenv)"
  fi
fi

export PATH="$HOME/.elan/bin:$PATH"
