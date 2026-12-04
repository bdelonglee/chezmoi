#!/usr/bin/env bash
# Thin wrapper so tmux's status-right #() substitution re-runs the real
# meeting check live on every status-bar refresh, instead of catppuccin's
# own show_meetings baking a one-time static snapshot at config-load time.
source "$HOME/.config/tmux/plugins/tmux-catppuccin/status/meetings.sh"
main
