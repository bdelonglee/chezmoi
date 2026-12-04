-- Rex configuration, migrated from tmux, Ghostty and WezTerm.

-- tmux (~/.config/tmux/tmux.conf), prefix ctrl+a
rex.bind("ctrl+a>r", "client.config.reload")                          -- tmux.conf:11
rex.bind("ctrl+a>0", "client.tab.goto", { index = 10 })               -- tmux.conf:55
rex.bind("ctrl+a>\\", "pane.split", { direction = "right" })          -- tmux.conf:58
rex.bind("ctrl+a>-", "pane.split", { direction = "down" })            -- tmux.conf:59
rex.bind("ctrl+a>shift+\\", "pane.split", { direction = "right" })    -- tmux.conf:60
rex.bind("ctrl+a>shift+-", "pane.split", { direction = "down" })      -- tmux.conf:61
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })        -- tmux.conf:66
rex.bind("ctrl+a>left", "pane.resize", { amount = 7, direction = "left" })   -- tmux.conf:70
rex.bind("ctrl+a>down", "pane.resize", { amount = 5, direction = "down" })   -- tmux.conf:71
rex.bind("ctrl+a>up", "pane.resize", { amount = 5, direction = "up" })       -- tmux.conf:72
rex.bind("ctrl+a>right", "pane.resize", { amount = 5, direction = "right" }) -- tmux.conf:73
rex.bind("ctrl+a>enter", "pane.move_to_new_tab")                      -- tmux.conf:76
rex.bind("ctrl+a>,", "client.tab.rename")                             -- tmux.conf:84
rex.bind("ctrl+a>shift+4", "session.rename")                          -- tmux.conf:86
rex.bind("ctrl+a>alt+-", "pane.balance")                              -- tmux.conf:129
rex.bind("ctrl+a>alt+\\", "pane.balance")                             -- tmux.conf:130

-- Repeat mode for tmux's bind -r bindings: ctrl+a then ctrl+r enters, enter or escape leaves.
rex.mode("repeat", { exclusive = true })
rex.bind("ctrl+a>ctrl+r", "client.mode.enter", { name = "repeat" })
rex.bind("repeat/enter", "client.mode.exit")
rex.bind("repeat/escape", "client.mode.exit")
rex.bind("repeat/left", "pane.resize", { amount = 7, direction = "left" })   -- tmux.conf:70
rex.bind("repeat/down", "pane.resize", { amount = 5, direction = "down" })   -- tmux.conf:71
rex.bind("repeat/up", "pane.resize", { amount = 5, direction = "up" })       -- tmux.conf:72
rex.bind("repeat/right", "pane.resize", { amount = 5, direction = "right" }) -- tmux.conf:73

-- Last session (tmux's prefix + L / switch-client -l): jump back and forth
-- between the current session and the one used before it. Uses the server's
-- focus history, so it also follows switches made from the sidebar or picker.
rex.action{
  name = "session_last",
  title = "Go to Last Session",
  category = "Session",
  keywords = "last previous recent alternate toggle back session switch-client",
  run = function(ctx)
    local r, err = rex.call("focus_history.reverse", { not_session_id = ctx.session_id })
    if not r then
      error("focus history unavailable: " .. tostring(err))
    end
    if not r.reversed then
      return false -- no other session in the focus history yet
    end
    rex.client.queue("session.select", { session_id = r.session_id, window_id = r.window_id })
  end,
}
rex.bind("ctrl+a>shift+l", "session_last")
rex.bind("cmd+shift+l", "session_last")

-- Scroll the focused pane's scrollback without entering copy mode (vim-like).
-- Full-screen programs (nvim, pi, btop...) use the alternate screen, which has
-- no scrollback: scroll those with the program's own keys.
rex.bind("cmd+shift+u", "client.scroll.pages", { count = -0.5 })  -- half page up
rex.bind("cmd+shift+d", "client.scroll.pages", { count = 0.5 })   -- half page down
rex.bind("cmd+shift+k", "client.scroll.lines", { count = -3 })    -- 3 lines up
rex.bind("cmd+shift+j", "client.scroll.lines", { count = 3 })     -- 3 lines down

-- Ghostty (~/.config/ghostty/config.ghostty); won over WezTerm on these keys
rex.bind("ctrl+shift+j", "pane.send_key", { key = "down" })           -- config.ghostty:30 csi:B
rex.bind("ctrl+shift+k", "pane.send_key", { key = "up" })             -- config.ghostty:31 csi:A


-- rex-navigator.nvim companion: ctrl+h/j/k/l move between Rex panes, and are
-- forwarded to Neovim when it runs in the pane (plugin installed by lazy.nvim).
local nav_ok, nav_err = pcall(function()
  local data = os.getenv("XDG_DATA_HOME") or (os.getenv("HOME") .. "/.local/share")
  dofile(data .. "/nvim/lazy/rex-navigator.nvim/rex/navigator.lua").setup()
end)
if not nav_ok then
  rex.log("warn", "rex-navigator not loaded: " .. tostring(nav_err))
end
