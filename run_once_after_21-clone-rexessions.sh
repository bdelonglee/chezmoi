#!/bin/sh
set -e

target="$HOME/.config/rex/plugins/rexessions"
if [ ! -d "$target/.git" ]; then
  git clone https://github.com/omerxx/rexessions.git "$target"
fi

# Local patches (temporary, until upstreamed or forked):
# - preview with colors: capture as VT (color codes only) and drop the \r
# - one line per terminal line: preview window without wrapping
# Safe to re-run: each sed only matches the original line.
sed -i '' 's|capture -s "$session" -b "$block" --trim \| tail -n 200|capture -s "$session" -b "$block" --format=vt --trim \| tr -d '"'"'\\r'"'"' \| tail -n 200|' \
  "$target/scripts/preview.sh"
sed -i '' 's|--preview-window="right,$preview_size%,wrap,follow"|--preview-window="right,$preview_size%,nowrap,follow"|' \
  "$target/scripts/picker.sh"
