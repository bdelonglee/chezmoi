#!/usr/bin/env bash
# Save QSpace Pro settings into chezmoi (run after changing settings/hotkeys in the app).
#  1. Exports the `settings_*` keys of the app's preferences to
#     ~/.config/qspace/settings.plist (readable XML). Cache, window state and
#     purchase info in the same plist are left out on purpose.
#  2. Re-adds every QSpace file chezmoi already manages (hotkeys, color rules...).
#  3. Shows what changed in the chezmoi repo. Commit/push is left to you.
# Restoring happens on `chezmoi apply` via run_onchange_after_30-qspace-settings.sh.

set -euo pipefail

DOMAIN="com.jinghaoshe.qspace.pro"
OUT="$HOME/.config/qspace/settings.plist"

# Keys that are tied to this Mac or are internal app state: never exported.
EXCLUDE=(
  settings_sidebar_location_sorting_items   # disk/volume IDs of this Mac
  settings_activity_log_imports_initialized # one-time internal flag
)

if pgrep -xq "QSpace Pro"; then
  echo "⚠ QSpace Pro is running: it may not have written its latest settings yet." >&2
  echo "  Quit it (⌘Q) for a complete export, then run this again." >&2
fi

mkdir -p "$(dirname "$OUT")"
defaults export "$DOMAIN" - | python3 -c '
import plistlib, sys
exclude = set(sys.argv[2:])
prefs = plistlib.loads(sys.stdin.buffer.read())
settings = {k: v for k, v in sorted(prefs.items())
            if k.startswith("settings_") and k not in exclude}
with open(sys.argv[1], "wb") as f:
    plistlib.dump(settings, f, fmt=plistlib.FMT_XML, sort_keys=True)
print(f"exported {len(settings)} settings -> {sys.argv[1]}")
' "$OUT" "${EXCLUDE[@]}"

# Add the export if new, then re-add everything QSpace-related chezmoi manages.
chezmoi add "$OUT"
chezmoi managed --include=files --path-style=absolute |
  grep -E 'com\.jinghaoshe\.qspace\.pro/' |
  while IFS= read -r f; do chezmoi re-add "$f"; done

echo
echo "Changes in chezmoi repo:"
git -C "$(chezmoi source-path)" status -s -uall -- . | grep -i -E 'qspace|jinghaoshe' || echo "  (none)"
