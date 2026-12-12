-- fingers.lua: a tmux-fingers-like picker for Rex.
--
-- Scans the focused pane's visible text for URLs, file paths, git hashes and
-- IP addresses, lists them in the command palette (latest output first), and
-- copies the chosen one to the clipboard.
--
-- Loaded from init.lua:  dofile(".../fingers.lua").setup()
-- Bound there to ctrl+a f (action "fingers").

local M = {}

local TERMINAL = "com.superlogical.terminal"

-- Kinds, in the order they are tried on each token.
local ICONS = { url = "link", path = "document", ip = "server", sha = "branch" }

-- Trailing characters that are punctuation around a match, not part of it.
local TRAIL = "[%.,;:!%?%)%]}>'\"`]+$"
local LEAD = "^[%(%[{<'\"`]+"

local function strip(s)
  s = s:gsub(LEAD, "")
  s = s:gsub(TRAIL, "")
  return s
end

local function valid_ip(ip)
  for octet in ip:gmatch("%d+") do
    if #octet > 3 or tonumber(octet) > 255 then return false end
  end
  return true
end

-- Find matches in one token. `add(kind, text)` records each.
local function scan_token(tok, add)
  tok = strip(tok)
  if #tok < 4 then return end

  -- URL: a whole token starting with a scheme or www.
  local url = tok:match("^%a[%w+%.%-]*://%S+") or tok:match("^www%.%S+%.%S+")
  if url then
    add("url", strip(url))
    return
  end

  -- IPv4 address, optionally with :port or /cidr. (Rex's Lua has no %f
  -- frontier pattern, so the neighbours are checked by hand: no digit or dot
  -- right before or after, which rules out version numbers like 1.2.3.4.5.)
  local init = 1
  while true do
    local s, e, ip = tok:find("(%d+%.%d+%.%d+%.%d+)", init)
    if not s then break end
    local before, after = tok:sub(s - 1, s - 1), tok:sub(e + 1, e + 1)
    if not before:find("[%d%.]") and not after:find("[%d%.]") and valid_ip(ip) then
      local suffix = tok:match("^[:/]%d+", e + 1) or ""
      add("ip", ip .. suffix)
    end
    init = e + 1
  end

  -- File path: contains a slash and a letter, optionally :line(:col).
  -- Absolute (/x), home (~/x), relative (./x, ../x) or dir/file.
  for p in tok:gmatch("[~%.%w_%-+@]*/[%w%._%-+@/~]*[%w_%-+@/~]") do
    local _, slashes = p:gsub("/", "")
    local pathlike = p:find("^[/~%.]") or slashes >= 2 or p:find("/$")
      or p:match("[^/]*$"):find("%.")
    if pathlike and p:find("%a%a") and not p:find("^/+$") and not p:find("://") then
      local full = tok:match(p:gsub("%p", "%%%0") .. "(:%d+:?%d*)")
      add("path", full and (p .. full):gsub(":$", "") or p)
    end
  end

  -- Git hash: a whole token of 7-40 lowercase hex chars, with at least one
  -- letter and one digit.
  local h = tok:match("^%x+$")
  if h and #h >= 7 and #h <= 40 and h == h:lower() and h:find("%d") and h:find("%a") then
    add("sha", h)
  end
end

-- How far back in the pane's history to look. Rex doesn't tell where the
-- app is scrolled to, so scan the screen plus recent history, newest first.
local MAX_LINES = 2000

-- Recent lines of the pane, bottom first, and how many of them are on screen.
local function recent_lines(block_id)
  local fmt = rex.block.call(TERMINAL, "format", { block_id = block_id, format = "text", trim = true, unwrap = true })
  local size = rex.block.call(TERMINAL, "size", { block_id = block_id }) or {}
  local lines = {}
  for line in ((fmt and fmt.content) or ""):gmatch("[^\n]*") do
    lines[#lines + 1] = line
  end
  -- Drop empty lines at the end (below the prompt).
  while #lines > 0 and lines[#lines] == "" do lines[#lines] = nil end
  local out = {}
  for i = #lines, math.max(1, #lines - MAX_LINES + 1), -1 do
    out[#out + 1] = lines[i]
  end
  return out, size.rows or #out
end

-- Shorten a folder for display: ~ for home, and "…" in the middle if long,
-- keeping the start and the end (the closest folders).
local function short_dir(dir, max)
  local home = os.getenv("HOME")
  if home and dir:sub(1, #home) == home then dir = "~" .. dir:sub(#home + 1) end
  if #dir <= max then return dir end
  local keep = math.floor((max - 1) / 2)
  return dir:sub(1, keep) .. "…" .. dir:sub(-(max - 1 - keep))
end

-- How a match is shown. Paths: file name first (the palette cuts long titles
-- at the end), folder underneath. Others: the match, with its screen line.
local function display(kind, text, context)
  if kind == "path" then
    local path, pos = text:match("^(.-)(:%d+:?%d*)$")
    path, pos = path or text, pos or ""
    local trimmed = path:gsub("/+$", "")
    local dir, name = trimmed:match("^(.*/)([^/]+)$")
    if not name then return text, context end
    if path:sub(-1) == "/" then name = name .. "/" end
    return name .. pos, short_dir(dir, 70)
  end
  return text, context
end

-- Matches in a list of lines (bottom first), as picker items. Lines past
-- `screen_rows` are above the screen: marked with an arrow.
function M.scan_lines(lines, screen_rows)
  screen_rows = screen_rows or #lines
  local items, seen = {}, {}
  for n, line in ipairs(lines) do
    local above = n > screen_rows
    local context = line:gsub("^%s+", ""):sub(1, 100)
    for tok in line:gmatch("[^%s|]+") do
      scan_token(tok, function(kind, text)
        if seen[text] then return end
        seen[text] = true
        local title, subtitle = display(kind, text, context)
        items[#items + 1] = { id = text, title = title, subtitle = subtitle, icon = ICONS[kind],
          detail = above and (kind .. " ↑") or kind, kind = kind }
      end)
    end
  end
  return items
end

-- Show the matches and return the chosen item (with its kind), or nil.
-- `only` limits the list to one kind of match, e.g. "url".
local function pick_match(ctx, title, only)
  local items = M.scan_lines(recent_lines(ctx.block_id))
  if only then
    local kept = {}
    for _, it in ipairs(items) do
      if it.kind == only then kept[#kept + 1] = it end
    end
    items = kept
  end
  if #items == 0 then
    rex.ui.pick{ title = "Fingers", placeholder = only and ("No " .. only .. " found") or "Nothing found", items = {} }
    return nil
  end
  -- The palette only gets its own fields; `kind` stays here.
  local shown = {}
  for i, it in ipairs(items) do
    shown[i] = { id = it.id, title = it.title, subtitle = it.subtitle, detail = it.detail, icon = it.icon }
  end
  local choice = rex.ui.pick{ title = title, placeholder = "Filter matches (↑ = above the screen)", items = shown }
  if not choice then return nil end
  for _, it in ipairs(items) do
    if it.id == choice then return it end
  end
end

-- ---------------------------------------------------------------- actions --

local function copy(text)
  rex.exec({ "pbcopy" }, { stdin = text })
end

-- Type the text into the pane, without pressing Enter.
local function paste(ctx, text)
  rex.block.call(TERMINAL, "write", { block_id = ctx.block_id, data = text })
end

-- Working directory of the program in the pane, used for relative paths.
local function pane_cwd(ctx)
  local p = rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
  return p and p.foreground and p.foreground.cwd or os.getenv("HOME")
end

-- "src/main.rs:10:3" -> absolute path, line (or nil).
local function resolve_path(ctx, text)
  local path, line = text:match("^(.-):(%d+)")
  path = path or text
  if path:sub(1, 2) == "~/" then
    path = os.getenv("HOME") .. path:sub(2)
  elseif path:sub(1, 1) ~= "/" then
    path = pane_cwd(ctx) .. "/" .. path:gsub("^%./", "")
  end
  return path, line
end

local function dirname(path)
  return path:match("^(.*)/[^/]*$") or path
end

-- The rex CLI, to change focus from a background command.
local REX_CLI = (os.getenv("REX_BIN_DIR") and (os.getenv("REX_BIN_DIR") .. "/rex"))
  or (os.getenv("HOME") .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex")

-- Open a new pane to the right of the current one and focus it. focus = true
-- alone isn't enough: when the palette closes after a choice, the app puts
-- focus back on the pane it was opened from. So a background command focuses
-- the new pane again once the palette has closed.
local function split_right(ctx, options)
  local res = rex.session.new_split{
    anchor_id = ctx.block_id,
    direction = "horizontal",
    side = "after",
    focus = true,
    layout = rex.layout.block{ flavor = "com.superlogical.terminal.shell", options = options },
  }
  local new = res and res.block_ids and res.block_ids[1]
  if not new then return end
  -- $0 = rex CLI, $1 = session, $2 = JSON args.
  rex.exec.start({ "sh", "-c", [[
    sleep 0.4
    "$0" api call -s "$1" session.focus_block "$2" >/dev/null 2>&1
  ]], REX_CLI, ctx.session_id, rex.json.encode({ block_id = new }) }, { detach = true })
end

-- Run a command in a new pane to the right of the current one.
local function run_in_split(ctx, command, cwd)
  split_right(ctx, { command = command, cwd = cwd })
end

-- What can be done with each kind of match. The first entry is the default.
local ACTIONS = {
  url = {
    { id = "open", title = "Open in browser", icon = "globe", run = function(_, it)
      local url = it.id:find("://") and it.id or ("https://" .. it.id)
      rex.client.queue("client.url.open", { url = url })
    end },
  },
  path = {
    { id = "nvim", title = "Open in nvim (new split)", icon = "code", run = function(ctx, it)
      local path, line = resolve_path(ctx, it.id)
      run_in_split(ctx, line and { "nvim", "+" .. line, path } or { "nvim", path }, dirname(path))
    end },
    { id = "cd", title = "Shell there (new split)", icon = "terminal", run = function(ctx, it)
      local path = resolve_path(ctx, it.id)
      local dir = rex.exec({ "test", "-d", path }).ok and path or dirname(path)
      split_right(ctx, { cwd = dir })
    end },
    { id = "open", title = "Open with default app", icon = "document", run = function(ctx, it)
      rex.exec({ "open", (resolve_path(ctx, it.id)) })
    end },
    { id = "reveal", title = "Reveal in Finder", icon = "folder", run = function(ctx, it)
      rex.exec({ "open", "-R", (resolve_path(ctx, it.id)) })
    end },
  },
  sha = {
    { id = "show", title = "git show (new split)", icon = "branch", run = function(ctx, it)
      run_in_split(ctx, { "git", "show", it.id }, pane_cwd(ctx))
    end },
  },
  ip = {
    { id = "ssh", title = "ssh to it (new split)", icon = "server", run = function(ctx, it)
      run_in_split(ctx, { "ssh", (it.id:match("^[%d%.]+")) }, pane_cwd(ctx))
    end },
  },
}

-- Copy and paste work for every kind.
local COMMON = {
  { id = "copy", title = "Copy", icon = "tag", run = function(_, it) copy(it.id) end },
  { id = "paste", title = "Paste into pane", icon = "plus", run = function(ctx, it) paste(ctx, it.id) end },
}

local function actions_for(kind)
  local list = {}
  for _, a in ipairs(ACTIONS[kind] or {}) do list[#list + 1] = a end
  for _, a in ipairs(COMMON) do list[#list + 1] = a end
  return list
end

function M.setup()
  -- ctrl+a f: pick a match and copy it.
  rex.action{
    name = "fingers",
    title = "Fingers: Copy URL, Path, Hash or IP…",
    category = "Pane",
    keywords = "fingers hints copy url link path file hash sha commit ip address tmux-fingers",
    run = function(ctx)
      local it = pick_match(ctx, "Fingers: copy")
      if not it then return false end
      copy(it.id)
      return it.id
    end,
  }

  -- ctrl+a u: URLs only, Enter opens the chosen one in the browser.
  rex.action{
    name = "fingers_urls",
    title = "Fingers: Open URL…",
    category = "Pane",
    keywords = "fingers url link open browser web",
    run = function(ctx)
      local it = pick_match(ctx, "Fingers: open URL", "url")
      if not it then return false end
      ACTIONS.url[1].run(ctx, it) -- Open in browser
      return it.id
    end,
  }

  -- ctrl+a shift+f: pick a match, then what to do with it.
  rex.action{
    name = "fingers_actions",
    title = "Fingers: Open, Paste or Copy…",
    category = "Pane",
    keywords = "fingers hints open browser url path nvim finder git show ssh paste copy tmux-fingers",
    run = function(ctx)
      local it = pick_match(ctx, "Fingers: choose a match")
      if not it then return false end
      local list = actions_for(it.kind)
      local items = {}
      for _, a in ipairs(list) do
        items[#items + 1] = { id = a.id, title = a.title, icon = a.icon, subtitle = it.id }
      end
      local choice = rex.ui.pick{ title = "Fingers: " .. it.kind, placeholder = "What to do", items = items }
      if not choice then return false end
      for _, a in ipairs(list) do
        if a.id == choice then
          a.run(ctx, it)
          return choice
        end
      end
    end,
  }
end

-- For tests (rex do): resolve paths and run actions without the pickers.
M._internal = { resolve_path = resolve_path, actions_for = actions_for, recent_lines = recent_lines }

return M
