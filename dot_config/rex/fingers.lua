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

-- Visible lines of the focused pane, bottom first.
local function visible_lines(block_id)
  local fmt = rex.block.call(TERMINAL, "format", { block_id = block_id, format = "text", trim = true, unwrap = true })
  local size = rex.block.call(TERMINAL, "size", { block_id = block_id }) or {}
  local lines = {}
  for line in ((fmt and fmt.content) or ""):gmatch("[^\n]*") do
    lines[#lines + 1] = line
  end
  local rows = size.rows or #lines
  local out = {}
  for i = #lines, math.max(1, #lines - rows + 1), -1 do
    out[#out + 1] = lines[i]
  end
  return out
end

-- Matches in a list of lines (bottom first), as picker items.
function M.scan_lines(lines)
  local items, seen = {}, {}
  for _, line in ipairs(lines) do
    local context = line:gsub("^%s+", ""):sub(1, 100)
    for tok in line:gmatch("[^%s|]+") do
      scan_token(tok, function(kind, text)
        if seen[text] then return end
        seen[text] = true
        items[#items + 1] = { id = text, title = text, subtitle = context, detail = kind, icon = ICONS[kind] }
      end)
    end
  end
  return items
end

local function collect(block_id)
  return M.scan_lines(visible_lines(block_id))
end

function M.setup()
  rex.action{
    name = "fingers",
    title = "Fingers: Copy URL, Path, Hash or IP…",
    category = "Pane",
    keywords = "fingers hints copy url link path file hash sha commit ip address tmux-fingers",
    run = function(ctx)
      local items = collect(ctx.block_id)
      if #items == 0 then
        rex.ui.pick{ title = "Fingers", placeholder = "Nothing found on screen", items = {} }
        return false
      end
      local choice = rex.ui.pick{ title = "Fingers: copy", placeholder = "Filter matches", items = items }
      if not choice then return false end
      rex.exec({ "pbcopy" }, { stdin = choice })
      return choice
    end,
  }
end

return M
