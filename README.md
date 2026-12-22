# Zero to hero.

Run on a fresh macOS or Linux machine (or re-run anytime to pull and apply upstream changes):

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/danielsuo/dot/main/.init)
```

Once cloned, you can also re-run locally:

```bash
~/dot/.init
```

Includes dotfiles (`zsh`, `tmux`, `neovim`, `wezterm`, `hammerspoon`, `karabiner`), core dev toolchains (`rustup` stable with `clippy`/`rustfmt`, `cargo-mutants`, `node` >= 22, `typescript`/`tsc`, `uv`, `gh`, `jq`, `ripgrep`), and agent/terminal tools (`claude-code`, `antigravity`/`antigravity-cli`, `codex`, `rex`).
