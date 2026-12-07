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

-- Ghostty (~/.config/ghostty/config.ghostty); won over WezTerm on these keys
rex.bind("ctrl+shift+j", "pane.send_key", { key = "down" })           -- config.ghostty:30 csi:B
rex.bind("ctrl+shift+k", "pane.send_key", { key = "up" })             -- config.ghostty:31 csi:A


-- ctrl+h/j/k/l (replaces rex-navigator.nvim's Rex companion, same idea):
-- in a pane running Neovim the key goes to Neovim, which moves between its own
-- splits and, at an edge, calls `rex do pane_focus_smart` (see the nvim repo,
-- lua/config/keymaps.lua). Elsewhere: the smart focus above, sharing its memory.
local function runs_nvim(p)
  return p and p.name == "nvim"
end

local function editor_running(ctx)
  local process = rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
  if not process then return false end
  if runs_nvim(process.foreground) then return true end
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
-- git show, ssh, paste into the pane, or copy.
local fingers_ok, fingers_err = pcall(function()
  local dir = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/rex"
  dofile(dir .. "/fingers.lua").setup()
end)
if fingers_ok then
  rex.bind("ctrl+a>f", "fingers")
  rex.bind("ctrl+a>shift+f", "fingers_actions")
else
  rex.log("warn", "fingers not loaded: " .. tostring(fingers_err))
end
