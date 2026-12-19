-- Rex configuration, migrated from tmux, Ghostty and WezTerm.

-- tmux (~/.config/tmux/tmux.conf), prefix ctrl+a
rex.bind("ctrl+a>r", "client.config.reload")                          -- tmux.conf:11
rex.bind("ctrl+a>0", "client.tab.goto", { index = 10 })               -- tmux.conf:55
-- tmux.conf:60-61 (ctrl+a | and ctrl+a _) now split the whole tab: see split_full below.
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })        -- tmux.conf:66
rex.bind("ctrl+a>left", "pane.resize", { amount = 7, direction = "left" })   -- tmux.conf:70
rex.bind("ctrl+a>down", "pane.resize", { amount = 5, direction = "down" })   -- tmux.conf:71
rex.bind("ctrl+a>up", "pane.resize", { amount = 5, direction = "up" })       -- tmux.conf:72
rex.bind("ctrl+a>right", "pane.resize", { amount = 5, direction = "right" }) -- tmux.conf:73
rex.bind("ctrl+a>enter", "pane.move_to_new_tab")                      -- tmux.conf:76
rex.bind("ctrl+a>,", "client.tab.rename")                             -- tmux.conf:84
rex.bind("ctrl+a>shift+4", "session.rename")                          -- tmux.conf:86
rex.bind("ctrl+a>[", "pane.copy_mode.enter")                         -- tmux copy mode (same as cmd+shift+c)
rex.bind("ctrl+a>alt+-", "pane.balance")                              -- tmux.conf:129
rex.bind("ctrl+a>alt+\\", "pane.balance")                             -- tmux.conf:130

-- Resize without the prefix: ctrl+cmd+arrow moves the pane's border (same
-- steps as ctrl+a arrow). Hold the keys to keep resizing.
rex.bind("ctrl+cmd+left", "pane.resize", { amount = 7, direction = "left" })
rex.bind("ctrl+cmd+right", "pane.resize", { amount = 5, direction = "right" })
rex.bind("ctrl+cmd+up", "pane.resize", { amount = 5, direction = "up" })
rex.bind("ctrl+cmd+down", "pane.resize", { amount = 5, direction = "down" })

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

-- Font size of ALL panes: changes the saved Terminal Font Size setting (one
-- step = 0.5 pt), unlike cmd+/cmd- (client.font.*), a temporary zoom.
-- cmd+shift+0 goes back to my usual size.
rex.bind("cmd+shift+=", "client.setting.terminal.typography.size", { increase = 1 })
rex.bind("cmd+shift+-", "client.setting.terminal.typography.size", { decrease = 1 })
rex.bind("cmd+shift+0", "client.setting.terminal.typography.size", { value = 17.5 })

-- Last tab (tmux's prefix + a / last-window): back and forth between the
-- current tab and the one used before it in this session. Same focus history
-- as session_last, limited to this session and to other tabs.
rex.action{
  name = "tab_last",
  title = "Go to Last Tab",
  category = "Tab",
  keywords = "last previous recent alternate toggle back tab window last-window",
  run = function(ctx)
    local view = rex.session.view{}
    local current
    for _, w in ipairs(view and view.windows or {}) do
      for _, layer in ipairs(w.layers or {}) do
        for _, b in ipairs(layer.blocks or {}) do
          if b.block_id == ctx.block_id then current = w.window_id end
        end
      end
    end
    local r, err = rex.call("focus_history.reverse", {
      session_id = ctx.session_id,
      not_window_id = current,
    })
    if not r then
      error("focus history unavailable: " .. tostring(err))
    end
    if not r.reversed then
      return false -- no other tab in this session's focus history yet
    end
    rex.client.queue("session.select", { session_id = r.session_id, window_id = r.window_id })
  end,
}

-- Tabs, tmux style (prefix ctrl+a). Rex's own cmd+t, cmd+1..9, shift+cmd+enter stay.
rex.bind("ctrl+a>c", "client.tab.new")             -- tmux: c new-window
rex.bind("ctrl+a>z", "pane.zoom")                  -- tmux: z zoom pane
rex.bind("ctrl+a>a", "tab_last")                   -- tmux: a last-window
rex.bind("ctrl+a>shift+7", "client.tab.close")     -- tmux: & kill-window (no confirmation in Rex)
rex.bind("ctrl+a>t", "client.toolbar.reveal")      -- show the auto-hidden toolbar/tabs (same as alt+cmd+t)
rex.bind("ctrl+a>w", "pane.go_to")                -- tmux: w choose-tree; Go to Anything (same as cmd+p)

-- Scroll the focused pane without entering copy mode (vim-like).
-- Shells: scroll Rex's scrollback. pi (full screen, no scrollback): send pi
-- its own transcript-scroll keys, bound in ~/.pi/agent/keybindings.json
-- (shift+pageUp/pageDown = half page, shift+up/down = one line).
-- Other full-screen programs (nvim...) have no scrollback: nothing happens.
local TERMINAL = "com.superlogical.terminal"

local function focused_is_pi(ctx)
  local p = rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
  local fg = p and p.foreground
  return fg ~= nil and (fg.argv0 == "pi" or fg.name == "pi")
end

rex.action{
  name = "scroll_smart",
  title = "Scroll Pane (or pi transcript)",
  category = "Pane",
  keywords = "scroll half page line up down scrollback pi transcript",
  args = { unit = "string", count = "number" }, -- unit: "page" or "line"
  run = function(ctx, args)
    local up = args.count < 0
    if focused_is_pi(ctx) then
      if args.unit == "page" then
        rex.client.queue("pane.send_key", { key = up and "shift+pageup" or "shift+pagedown" })
      else
        for _ = 1, math.abs(args.count) do
          rex.client.queue("pane.send_key", { key = up and "shift+up" or "shift+down" })
        end
      end
    elseif args.unit == "page" then
      rex.client.queue("client.scroll.pages", { count = args.count })
    else
      rex.client.queue("client.scroll.lines", { count = args.count })
    end
  end,
}
rex.bind("cmd+shift+u", "scroll_smart", { unit = "page", count = -0.5 }) -- half page up
rex.bind("cmd+shift+d", "scroll_smart", { unit = "page", count = 0.5 })  -- half page down
rex.bind("cmd+shift+k", "scroll_smart", { unit = "line", count = -3 })   -- 3 lines up
rex.bind("cmd+shift+j", "scroll_smart", { unit = "line", count = 3 })    -- 3 lines down

-- Balance a tab on the server: every pane gets an equal share along each
-- split's direction. (The app's pane.balance can't be used right after a split:
-- it works on the app's copy of the layout, which doesn't have the new pane yet.)
-- Weight of a subtree along a direction: a pane = 1, a split in that direction
-- = sum of both halves, a split across it = the larger half.
local function weight(node, dir)
  if not node.split then return 1 end
  local a, b = weight(node.split.before, dir), weight(node.split.after, dir)
  if node.split.direction == dir then return a + b end
  return math.max(a, b)
end

local function first_block(node)
  if node.block_id then return node.block_id end
  return first_block(node.split.before)
end

local function balance_node(node)
  if not node.split then return end
  local s = node.split
  local a, b = weight(s.before, s.direction), weight(s.after, s.direction)
  rex.session.resize_pane{
    direction = s.direction,
    before_block_id = first_block(s.before),
    after_block_id = first_block(s.after),
    ratio = a / (a + b),
  }
  balance_node(s.before)
  balance_node(s.after)
end

-- Root of the tiled layout of the tab that holds block_id.
local function tiled_root_of(block_id)
  local view = rex.session.view{}
  for _, w in ipairs(view and view.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      if layer.kind == "tiled" then
        for _, b in ipairs(layer.blocks or {}) do
          if b.block_id == block_id then return layer.layout end
        end
      end
    end
  end
end

local function balance_tab_of(block_id)
  local root = tiled_root_of(block_id)
  if root then balance_node(root) end
end

-- ctrl+a \ : balance the whole tab (every pane gets an equal share).
rex.action{
  name = "balance_tab",
  title = "Balance Whole Tab",
  category = "Pane",
  keywords = "balance even equalize equalise layout tab panes",
  run = function(ctx)
    balance_tab_of(ctx.block_id)
  end,
}
rex.bind("ctrl+a>\\", "balance_tab")

-- Smart pane move (alt+shift+cmd+arrow). With a pane in that direction: swap
-- with it (Rex's own move). At the edge, e.g. two panes side by side and
-- "down": re-dock the pane below its neighbour instead of doing nothing.
-- The tab is balanced afterwards.
local function leaves(node, out)
  out = out or {}
  if node.block_id then
    out[#out + 1] = { id = node.block_id, x = node.rect[1], y = node.rect[2], w = node.rect[3], h = node.rect[4] }
  else
    leaves(node.split.before, out)
    leaves(node.split.after, out)
  end
  return out
end

-- The subtree on the other side of the split that directly holds block_id.
local function sibling_of(node, block_id)
  if not node.split then return nil end
  local s = node.split
  if s.before.block_id == block_id then return s.after end
  if s.after.block_id == block_id then return s.before end
  return sibling_of(s.before, block_id) or sibling_of(s.after, block_id)
end

local EPS = 1e-6
local function overlaps(a1, alen, b1, blen)
  return a1 < b1 + blen - EPS and b1 < a1 + alen - EPS
end

local function has_neighbour(me, panes, dir)
  for _, o in ipairs(panes) do
    if o.id ~= me.id then
      if dir == "down" and o.y >= me.y + me.h - EPS and overlaps(me.x, me.w, o.x, o.w) then return true end
      if dir == "up" and o.y + o.h <= me.y + EPS and overlaps(me.x, me.w, o.x, o.w) then return true end
      if dir == "right" and o.x >= me.x + me.w - EPS and overlaps(me.y, me.h, o.y, o.h) then return true end
      if dir == "left" and o.x + o.w <= me.x + EPS and overlaps(me.y, me.h, o.y, o.h) then return true end
    end
  end
  return false
end

rex.action{
  name = "pane_move_smart",
  title = "Move Pane (swap or re-dock)",
  category = "Pane",
  keywords = "move pane swap left right up down dock rearrange",
  args = { direction = "string" }, -- left, right, up, down
  run = function(ctx, args)
    local dir = args.direction
    local root = tiled_root_of(ctx.block_id)
    if not root or not root.split then return false end -- alone in the tab
    local panes = leaves(root)
    local me
    for _, p in ipairs(panes) do if p.id == ctx.block_id then me = p end end
    if not me then return false end

    if has_neighbour(me, panes, dir) then
      rex.client.queue("pane.move." .. dir) -- swap with that neighbour
      return true
    end

    -- At the edge: dock next to the pane of the sibling group closest to that edge.
    local sibling = sibling_of(root, ctx.block_id)
    if not sibling then return false end
    local anchor
    for _, p in ipairs(leaves(sibling)) do
      local score = (dir == "down" and p.y + p.h) or (dir == "up" and -p.y)
        or (dir == "right" and p.x + p.w) or -p.x
      if not anchor or score > anchor.score + EPS then anchor = { id = p.id, score = score } end
    end
    local _, err = rex.session.move_block{
      block_id = ctx.block_id,
      anchor_block_id = anchor.id,
      direction = (dir == "up" or dir == "down") and "vertical" or "horizontal",
      side = (dir == "down" or dir == "right") and "after" or "before",
    }
    if err then error("move: " .. tostring(err)) end
    balance_tab_of(ctx.block_id)
    rex.session.focus_block{ block_id = ctx.block_id }
  end,
}
rex.bind("alt+shift+cmd+left", "pane_move_smart", { direction = "left" })
rex.bind("alt+shift+cmd+right", "pane_move_smart", { direction = "right" })
rex.bind("alt+shift+cmd+up", "pane_move_smart", { direction = "up" })
rex.bind("alt+shift+cmd+down", "pane_move_smart", { direction = "down" })

-- Smart pane focus (alt+cmd+arrow, and ctrl+h/j/k/l below, including from
-- Neovim at the edge of its splits). When several panes touch the current one
-- on that side, go to the one used most recently instead of Rex's pick.
-- Rex has no focus events, so this keeps its own memory: every smart move
-- stamps the pane you leave and the one you land on (mouse clicks aren't seen).
-- Nothing remembered yet, or no pane on that side: Rex's own directional move
-- (wraps around, like Rex's default). The memory resets when the config reloads.
local last_used, clock = {}, 0
local function stamp(block_id)
  clock = clock + 1
  last_used[block_id] = clock
end

local TOUCH = 1e-3 -- tolerance for "edges touch"
local function touching_neighbours(me, panes, dir)
  local out = {}
  for _, o in ipairs(panes) do
    if o.id ~= me.id then
      local ok = false
      if dir == "left" then ok = math.abs(o.x + o.w - me.x) < TOUCH and overlaps(me.y, me.h, o.y, o.h)
      elseif dir == "right" then ok = math.abs(me.x + me.w - o.x) < TOUCH and overlaps(me.y, me.h, o.y, o.h)
      elseif dir == "up" then ok = math.abs(o.y + o.h - me.y) < TOUCH and overlaps(me.x, me.w, o.x, o.w)
      elseif dir == "down" then ok = math.abs(me.y + me.h - o.y) < TOUCH and overlaps(me.x, me.w, o.x, o.w)
      end
      if ok then out[#out + 1] = o end
    end
  end
  return out
end

local function smart_focus(block_id, dir)
  stamp(block_id) -- the pane we leave (also covers arriving by click)

  local target
  local root = tiled_root_of(block_id)
  if root and root.split then
    local panes = leaves(root)
    local me
    for _, p in ipairs(panes) do if p.id == block_id then me = p end end
    if me then
      local candidates = touching_neighbours(me, panes, dir)
      if #candidates == 1 then
        target = candidates[1].id
      else
        local best, best_t = nil, 0 -- 0: never used, leave the pick to Rex
        for _, o in ipairs(candidates) do
          local t = last_used[o.id] or 0
          if t > best_t then best, best_t = o, t end
        end
        if best then target = best.id end
      end
    end
  end

  if target then
    local _, err = rex.session.focus_block{ block_id = target }
    if err then error("focus: " .. tostring(err)) end
  else
    -- Rex's own choice. Session API (not the app's pane.focus) so it also
    -- works when Neovim calls this through `rex do`.
    local r, err = rex.session.focus_direction{ direction = dir, wrap = true }
    if not r then error("focus: " .. tostring(err)) end
    target = r.block_id
  end
  if target then stamp(target) end
end

rex.action{
  name = "pane_focus_smart",
  title = "Focus Pane (most recent on that side)",
  category = "Pane",
  keywords = "focus pane left right up down recent last previous neighbour",
  args = { direction = "string" }, -- left, right, up, down
  repeats = true,
  run = function(ctx, args)
    smart_focus(ctx.block_id, args.direction)
  end,
}
rex.bind("alt+cmd+left", "pane_focus_smart", { direction = "left" })
rex.bind("alt+cmd+right", "pane_focus_smart", { direction = "right" })
rex.bind("alt+cmd+up", "pane_focus_smart", { direction = "up" })
rex.bind("alt+cmd+down", "pane_focus_smart", { direction = "down" })

-- Normal split + balance. The app's Autobalance Splits setting is off (so
-- split_full below keeps its 30%), so normal splits balance explicitly.
-- Closing a pane doesn't rebalance: ctrl+a \ balances by hand.
rex.action{
  name = "split_balanced",
  title = "Split Pane and Balance",
  category = "Pane",
  keywords = "split balance even equalize pane",
  args = { direction = "string" }, -- right, down, left, up, auto
  run = function(ctx, args)
    -- Split on the server first (done when the call returns), then let the app
    -- balance. Queuing the app's pane.split + pane.balance doesn't work: the
    -- app splits asynchronously, so balance ran before the new pane existed.
    local dir = args.direction
    if dir == "auto" then
      -- Best fit: split along the pane's longer side (in pixels).
      local s = rex.block.call(TERMINAL, "size", { block_id = ctx.block_id }) or {}
      local w = (s.columns or 1) * (s.cell_width_px or 1)
      local h = (s.rows or 1) * (s.cell_height_px or 1)
      dir = (w >= h) and "right" or "down"
    end

    local p = rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
    local cwd = p and p.foreground and p.foreground.cwd or nil

    local res, err = rex.session.new_split{
      anchor_id = ctx.block_id,
      direction = (dir == "left" or dir == "right") and "horizontal" or "vertical",
      side = (dir == "left" or dir == "up") and "before" or "after",
      focus = true,
      layout = rex.layout.block{ flavor = "com.superlogical.terminal.shell", options = { cwd = cwd } },
    }
    if not res then error("split: " .. tostring(err)) end
    balance_tab_of(res.block_ids[1])
  end,
}
rex.bind("cmd+shift+left", "split_balanced", { direction = "left" })
rex.bind("cmd+shift+right", "split_balanced", { direction = "right" })
rex.bind("cmd+shift+up", "split_balanced", { direction = "up" })
rex.bind("cmd+shift+down", "split_balanced", { direction = "down" })
-- Same splits on the home row (vim keys). These replace the old Ghostty
-- ctrl+shift+j/k "send down/up" bindings, which did nothing in Rex.
rex.bind("ctrl+shift+h", "split_balanced", { direction = "left" })
rex.bind("ctrl+shift+j", "split_balanced", { direction = "down" })
rex.bind("ctrl+shift+k", "split_balanced", { direction = "up" })
rex.bind("ctrl+shift+l", "split_balanced", { direction = "right" })
rex.bind("cmd+d", "split_balanced", { direction = "right" })
rex.bind("cmd+enter", "split_balanced", { direction = "auto" })

-- Full-tab split (like tmux's split-window -f): the new pane goes beside the
-- whole tab, not just the focused pane. E.g. two panes side by side +
-- ctrl+a _ -> a new full-width pane below both. Starts in the focused pane's
-- directory.
rex.action{
  name = "split_full",
  title = "Split Whole Tab",
  category = "Pane",
  keywords = "split full width height whole tab window root global below right",
  args = { direction = "string" }, -- "down" or "right"
  run = function(ctx, args)
    local view, err = rex.session.view{}
    if not view then error("session view: " .. tostring(err)) end

    -- Root of the tiled layout of the tab that holds the focused pane.
    local root
    for _, w in ipairs(view.windows or {}) do
      local tiled, has_block = nil, false
      for _, layer in ipairs(w.layers or {}) do
        if layer.kind == "tiled" then tiled = layer end
        for _, b in ipairs(layer.blocks or {}) do
          if b.block_id == ctx.block_id then has_block = true end
        end
      end
      if has_block and tiled then root = tiled.layout end
    end
    if not root then error("focused pane not found in a tab") end
    local anchor = (root.split and root.split.split_id) or root.block_id

    local p = rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
    local cwd = p and p.foreground and p.foreground.cwd or nil

    local res, serr = rex.session.new_split{
      anchor_id = anchor,
      direction = args.direction == "right" and "horizontal" or "vertical",
      side = "after",
      -- Existing panes keep 70%, the new pane gets 30%. Needs the app's
      -- Settings > Interface > Autobalance Splits off, which evens panes out.
      ratio = 0.7,
      focus = true,
      layout = rex.layout.block{ flavor = "com.superlogical.terminal.shell", options = { cwd = cwd } },
    }
    if not res then error("split: " .. tostring(serr)) end
  end,
}
rex.bind("ctrl+a>shift+-", "split_full", { direction = "down" })    -- ctrl+a _ : full-width pane below
rex.bind("ctrl+a>shift+\\", "split_full", { direction = "right" })  -- ctrl+a | : full-height pane on the right

-- Floating panes as scratchpads (idea from omerxx's Rex config).
-- ctrl+a p: new floating pane. ctrl+a m: in a floating pane, minimize it
-- (its program keeps running); from anywhere else, bring a hidden one back:
-- directly if there is one, with a picker if there are several, and a new
-- floating pane if there are none. Rex's own alt+cmd+m / alt+cmd+enter stay.
local REX_CLI = (os.getenv("REX_BIN_DIR") and (os.getenv("REX_BIN_DIR") .. "/rex"))
  or (os.getenv("HOME") .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex")

-- Call a server method again 0.4 s later, once the palette has closed (the
-- app puts focus back on the pane the palette came from when it closes).
local function call_after_palette(ctx, method, args)
  rex.exec.start({ "sh", "-c", [[
    sleep 0.4
    "$0" api call -s "$1" "$2" "$3" >/dev/null 2>&1
  ]], REX_CLI, ctx.session_id, method, rex.json.encode(args) }, { detach = true })
end

-- "nvim · ~/.config/rex" for a floating layer's first pane.
local function describe_layer(layer)
  local parts = {}
  for _, b in ipairs(layer.blocks or {}) do
    local p = rex.block.call(TERMINAL, "process", { block_id = b.block_id })
    local fg = p and p.foreground or {}
    local cwd = (fg.cwd or ""):gsub("^" .. os.getenv("HOME"), "~")
    parts[#parts + 1] = (fg.name or b.label or "pane") .. " · " .. cwd
  end
  return table.concat(parts, "  |  ")
end

rex.action{
  name = "float_toggle",
  title = "Minimize or Restore Floating Pane",
  category = "Pane",
  keywords = "floating float scratchpad minimize restore hide show popup",
  run = function(ctx)
    local view = rex.session.view{}
    local window
    for _, w in ipairs(view and view.windows or {}) do
      for _, layer in ipairs(w.layers or {}) do
        for _, b in ipairs(layer.blocks or {}) do
          if b.block_id == ctx.block_id then window = w end
        end
      end
    end
    if not window then return false end

    local hidden = {}
    for _, layer in ipairs(window.layers or {}) do
      if layer.kind == "floating" then
        if layer.state == "minimized" then
          hidden[#hidden + 1] = layer
        else
          for _, b in ipairs(layer.blocks or {}) do
            if b.block_id == ctx.block_id then -- in a visible float: hide it
              rex.session.set_layer_state{ layer_id = layer.layer_id, state = "minimized" }
              return "minimized"
            end
          end
        end
      end
    end

    if #hidden == 0 then
      rex.client.queue("pane.new_floating")
      return "new"
    end

    local layer_id = hidden[1].layer_id
    if #hidden > 1 then
      local items = {}
      for i, layer in ipairs(hidden) do
        items[i] = { id = layer.layer_id, title = i .. ": " .. describe_layer(layer), icon = "terminal" }
      end
      layer_id = rex.ui.pick{ title = "Restore floating pane", placeholder = "Filter", items = items }
      if not layer_id then return false end
    end
    local args = { layer_id = layer_id, state = "normal", focus = true }
    rex.session.set_layer_state(args)
    if #hidden > 1 then
      args.session_id = ctx.session_id
      call_after_palette(ctx, "session.set_layer_state", args)
    end
    return "restored"
  end,
}
rex.bind("ctrl+a>p", "pane.new_floating")
rex.bind("ctrl+a>m", "float_toggle")

-- Option+C on macOS types "ç". Send a real Alt+C (ESC c) instead, so fzf's
-- cd widget (ALT-C) works in zsh.
rex.action{
  name = "send_alt_c",
  title = "Send Alt+C (ESC c)",
  category = "Pane",
  keywords = "alt meta option fzf cd",
  run = function(ctx)
    rex.block.call(TERMINAL, "write", { block_id = ctx.block_id, data = "\27c" })
  end,
}
rex.bind("alt+c", "send_alt_c")



-- ctrl+h/j/k/l (like vim-tmux-navigator, no plugin needed):
-- in a pane running Neovim the key goes to Neovim, which moves between its own
-- splits and, at an edge, calls `rex do pane_focus_smart` (see the nvim repo,
-- lua/config/keymaps.lua). Elsewhere: the smart focus above, sharing its memory.
local function runs_nvim(p)
  return p and p.name == "nvim"
end

-- Pickers that use ctrl+j/k to move in their list get ctrl+h/j/k/l too:
-- sesh (ctrl+a s), found by its program name, and rexessions (ctrl+a o),
-- found by its pane label (Rex sees only "bash": fzf runs in a pipeline).
-- Not possible for fzf inside zsh (ctrl+r, alt+c): Rex reports plain "zsh".
local KEY_OWNERS = { sesh = true }
local KEY_OWNER_LABELS = { rexessions = true }

local function block_label(block_id)
  local view = rex.session.view{}
  for _, w in ipairs(view and view.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == block_id then return b.label end
      end
    end
  end
end

local function editor_running(ctx)
  local process = rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
  if not process then return false end
  if runs_nvim(process.foreground) then return true end
  if process.foreground and KEY_OWNERS[process.foreground.name] then return true end
  if KEY_OWNER_LABELS[block_label(ctx.block_id) or ""] then return true end
  -- A program started from Neovim (e.g. in :terminal) has nvim as an ancestor.
  for _, ancestor in ipairs(process.ancestors or {}) do
    if runs_nvim(ancestor) then return true end
  end
  return false
end

for key, dir in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  local name = "navigate_smart_" .. dir
  rex.action{
    name = name,
    title = "Navigate " .. dir .. " through Neovim and Rex (smart)",
    category = "Navigation",
    repeats = true,
    run = function(ctx)
      if editor_running(ctx) then
        -- pane.send_key bypasses Rex bindings, so this can't loop back here.
        rex.client.queue("pane.send_key", { key = "ctrl+" .. key })
      else
        smart_focus(ctx.block_id, dir)
      end
    end,
  }
  rex.bind("ctrl+" .. key, name)
end

-- Fingers (like tmux-fingers): ctrl+a f lists URLs, file paths, git hashes and
-- IP addresses visible in the focused pane, and copies the chosen one.
-- ctrl+a shift+f picks a match, then an action: open (browser, nvim, Finder),
-- git show, ssh, paste into the pane, or copy. ctrl+a u: URLs only, Enter opens.
local fingers_ok, fingers_err = pcall(function()
  require("plugins.fingers").setup() -- plugins/fingers.lua
end)
if fingers_ok then
  rex.bind("ctrl+a>f", "fingers")
  rex.bind("ctrl+a>shift+f", "fingers_actions")
  rex.bind("ctrl+a>u", "fingers_urls")
else
  rex.log("warn", "fingers not loaded: " .. tostring(fingers_err))
end

-- Rexessions (omerxx/rexessions, cloned in plugins/ by chezmoi's
-- run_once_after_21-clone-rexessions.sh, with local preview patches): ctrl+a o
-- opens a session picker with fzf and a preview of each session's terminal.
-- Needs fzf, jq and Rex's Remote Control setting.
local rexessions_ok, rexessions_err = pcall(function()
  require("plugins.rexessions").setup({ key = "ctrl+a>o", preview = 0.8 }) -- plugins/rexessions/init.lua
end)
if not rexessions_ok then
  rex.log("warn", "rexessions not loaded: " .. tostring(rexessions_err))
end

-- sesh (joshmedeski/sesh, Homebrew): session manager that also lists zoxide
-- folders and configured sessions (~/.config/sesh/sesh.toml); picking a folder
-- creates a session there. Used alongside rexessions (ctrl+a o).
--   ctrl+a s: sesh picker in a floating pane
-- Not used: sesh last (session_last instead) and sesh url (fingers_urls on
-- ctrl+a u instead: in Rex, sesh url reads the tab's first pane, not yours).
-- Adapted from sesh's README (Rex section). Needs Remote Control.
local SESH = "/opt/homebrew/bin/sesh"
-- The popup runs without a login shell (shell = "none", much faster), so sesh
-- gets an explicit PATH: Homebrew (zoxide, eza for previews) + the rex binary.
local SESH_PATH = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" .. os.getenv("HOME")
  .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS"

-- Open sesh in a floating pane over the current tab; it closes when sesh exits.
local function sesh_popup(ctx, args, bounds)
  local ok, err = rex.session.new_layer{
    bounds = bounds,
    focus = true,
    layout = rex.layout.block{
      flavor = "com.superlogical.terminal.shell",
      options = {
        command = { "/usr/bin/env", "PATH=" .. SESH_PATH, "SESH_REX_CLIENT=" .. (ctx.client_id or ""), SESH, unpack(args) },
        shell = "none",
      },
    },
  }
  if ok == nil then error(err, 0) end
end

rex.action{
  name = "sesh_pick",
  title = "Sesh Picker",
  category = "Session",
  keywords = "sesh session switch create zoxide folder project picker",
  run = function(ctx)
    sesh_popup(ctx, { "picker" }, { 0.1, 0.1, 0.8, 0.8 })
  end,
}
rex.bind("ctrl+a>s", "sesh_pick")

-- Program Resume: what comes back in a pane after a Rex server restart (reboot).
-- pi, Claude Code, Codex... have built-in rules. Check with `rex config check`.
local HOME = os.getenv("HOME")
local STATE = os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")

-- Neovim, via the nvim-osc7577 plugin (nvim repo, lua/plugins/osc7577.lua): it
-- reports `nvim -S <session file>`. Trusted only for its own session folder,
-- since -S runs the file as a script.
rex.set("resume.trust.nvim", {
  command = { "nvim", "-S", rex.match.under(STATE .. "/nvim/osc7577") },
  flags = { ["-S"] = { "drop", values = 1 } },
})

-- Programs that don't report: `detect` reruns the same command line in the
-- same folder. Based on ken3ypa/rex-resume-rules (flags that could run
-- arbitrary code are left out, so a command using them isn't resumed).
rex.set("resume.trust.lazygit", { command = { "lazygit" }, detect = true, flags = {
  ["--debug"] = "keep", ["-d"] = "keep",
  ["--filter"] = { "keep", values = 1 }, ["-f"] = { "keep", values = 1 },
  ["--screen-mode"] = { "keep", values = 1 }, ["-sm"] = { "keep", values = 1 },
} })
rex.set("resume.trust.btop", { command = { "btop" }, detect = true, flags = {
  ["--low-color"] = "keep", ["-l"] = "keep", ["--utf-force"] = "keep",
  ["--preset"] = { "keep", values = 1 }, ["-p"] = { "keep", values = 1 },
  ["--update"] = { "keep", values = 1 }, ["-u"] = { "keep", values = 1 },
} })
rex.set("resume.trust.htop", { command = { "htop" }, detect = true, flags = {
  ["-d"] = { "keep", values = 1 }, ["--delay"] = { "keep", values = 1 },
  ["-F"] = { "keep", values = 1 }, ["--filter"] = { "keep", values = 1 },
  ["-s"] = { "keep", values = 1 }, ["--sort-key"] = { "keep", values = 1 },
  ["-t"] = "keep", ["--tree"] = "keep",
  ["-u"] = { "keep", values = 1 }, ["--user"] = { "keep", values = 1 },
} })
rex.set("resume.trust.spf", { command = { "spf" }, detect = true }) -- superfile
-- lazyrsync TUI only (bare command): its `run` subcommand would start a sync
-- again, so it is not part of the pattern and isn't resumed.
rex.set("resume.trust.lazyrsync", { command = { "lazyrsync" }, detect = true })
-- ssh to any host (no remote command; -o/-F left out: ProxyCommand).
rex.set("resume.trust.ssh", { command = { "ssh", rex.match.any }, detect = true, flags = {
  ["-4"] = "keep", ["-6"] = "keep", ["-A"] = "keep", ["-N"] = "keep",
  ["-T"] = "keep", ["-t"] = "keep",
  ["-D"] = { "keep", values = 1 }, ["-i"] = { "keep", values = 1 },
  ["-J"] = { "keep", values = 1 }, ["-L"] = { "keep", values = 1 },
  ["-l"] = { "keep", values = 1 }, ["-p"] = { "keep", values = 1 },
  ["-R"] = { "keep", values = 1 },
} })
-- tail -f / -F of a file in your home folder.
rex.set("resume.trust.tail", { command = { "tail", rex.match.under(HOME) }, detect = true, flags = {
  ["-f"] = "keep", ["-F"] = "keep", ["-n"] = { "keep", values = 1 },
} })
