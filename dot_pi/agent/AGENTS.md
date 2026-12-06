# About me and my setup
- macOS (Apple Silicon), Homebrew in /opt/homebrew. Use BSD-compatible commands
  (e.g. `sed -i ''`) or the GNU tools only if installed.
- Shell: zsh in vi mode, Starship prompt. Interactive aliases: cd=z (zoxide),
  ls=eza, cat=bat — your bash tool doesn't load them, but keep them in mind
  when suggesting commands to me.
- Editor: Neovim (config in ~/.config/nvim, its own git repo). Suggest Neovim
  solutions, never VS Code.
- Terminal: Rex is my main terminal (config ~/.config/rex/init.lua). tmux in
  Ghostty is my previous setup, still configured but no longer the default:
  target Rex unless I mention tmux or Ghostty.
- I work in VFX (Nuke, Maya, RV, image sequences, EXR, ffmpeg, OIIO).

# Dotfiles (chezmoi)
- My dotfiles are managed by chezmoi. Source: ~/.local/share/chezmoi
  (git, pushed to GitHub). Read its README.md before structural changes.
- Edit the live file (e.g. ~/.zshrc), then `chezmoi re-add <file>`;
  for new files `chezmoi add <file>`. Check with `chezmoi status` (empty = in sync).
- Never add secrets to chezmoi (~/.pi/agent/auth.json, passwords, tokens, licenses).
- Some configs are separate git repos (nvim, aerospace, karabiner, snippets,
  raycast...), only cloned by chezmoi: commit/push those in their own folder.
- Homebrew packages are listed in ~/.local/share/chezmoi/dot_Brewfile so a clean
  install gets everything. When installing or removing a brew package, update the
  Brewfile (right section, short comment). Check drift with
  `brew bundle check --global` and `brew bundle cleanup --global`.
- Commit and push the chezmoi repo only after I confirm.
