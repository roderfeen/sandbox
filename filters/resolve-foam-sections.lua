-- resolve-foam-sections.lua

-- Get file path of found embed
local wrap_option = false
local DEBUG = false
local REPO_ROOT = nil

-- Early repo root detection and env debug flag (helps when Pandoc(doc) hasn't run yet)
do
  local fh = io.popen("git rev-parse --show-toplevel 2>/dev/null")
  if fh then
    local r = fh:read("*l")
    fh:close()
    if r and #r > 0 then REPO_ROOT = r end
  end
  local env = os.getenv('FOAM_EMBED_DEBUG')
  if env == '1' or env == 'true' then DEBUG = true end
  if DEBUG then io.stderr:write("[foam-embed] early-detection: repo_root=" .. tostring(REPO_ROOT) .. ", env_debug="..tostring(env).."\n") end
end

local function slugify(s)
  s = (s or "")
  s = s:lower()
  s = s:gsub("%s+", "-")
  s = s:gsub("[^%w%-]", "")
  s = s:gsub("-+", "-")
  s = s:gsub("^%-", ""):gsub("%-$", "")
  return s
end

local function read_file(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local content = f:read("*a")
  f:close()
  return content
end

local function fetch_via_mediabag(uri)
  if not pandoc.mediabag or not pandoc.mediabag.fetch then return nil end
  local ok, mt_or_err, content = pcall(function() return pandoc.mediabag.fetch(uri) end)
  if not ok then return nil end
  -- pandoc.mediabag.fetch returns (mime, contents) when successful, or nil when not found
  if content then return content end
  if type(mt_or_err) == 'string' and mt_or_err ~= '' then
    -- sometimes returns (mime, contents) where mime is first return, contents second
    return content
  end
  return nil
end


local function escape_shell_single_quotes(s)
  return (s:gsub("'", "'\\''"))
end

local function find_file(basename)
  -- If path looks like it has directories or extension, try it directly first
  if basename:find("/") or basename:match("%.md$") or basename:match("%.qmd$") then
    local path = basename
    -- if no extension provided, try .md then .qmd; if extension provided, try it directly
    if not (path:match("%.md$") or path:match("%.qmd$")) then
      local cand1 = path .. ".md"
      local f1 = io.open(cand1, "r")
      if f1 then f1:close(); return cand1 end
      local cand2 = path .. ".qmd"
      local f2 = io.open(cand2, "r")
      if f2 then f2:close(); return cand2 end
    else
      local f = io.open(path, "r")
      if f then f:close(); return path end
    end

    -- try relative find across a few parent roots (repo layout)
    local search_roots = {".", "..", "../..", "../../.."}    if REPO_ROOT and #REPO_ROOT > 0 then table.insert(search_roots, 1, REPO_ROOT) end    for _, root in ipairs(search_roots) do
      -- build command and optionally log it
      local cmd = "find " .. root .. " -type f -path '*" .. escape_shell_single_quotes(basename) .. "*' \\(-iname '*.md' -o -iname '*.qmd'\\) 2>/dev/null | sed -n '1p'"
      if DEBUG then io.stderr:write("[foam-embed] CMD: " .. cmd .. "\n") end
      local fh = io.popen(cmd)
      local p = nil
      if fh then p = fh:read("*l"); fh:close() end
      if DEBUG then io.stderr:write("[foam-embed] OUT: " .. tostring(p) .. "\n") end
      if p and #p > 0 then return p end
    end
    -- try git ls-files here as an early fallback for tracked files
    if REPO_ROOT and #REPO_ROOT > 0 then
      local esc = escape_shell_single_quotes(basename)
      local git_cmd = "git -C " .. REPO_ROOT .. " ls-files | grep -i -m 1 '" .. esc .. "'"
      if DEBUG then io.stderr:write("[foam-embed] GIT CMD: " .. git_cmd .. "\n") end
      local gh = io.popen(git_cmd)
      local gline = nil
      if gh then gline = gh:read("*l"); gh:close() end
      if DEBUG then io.stderr:write("[foam-embed] GIT OUT: " .. tostring(gline) .. "\n") end
      if gline and #gline > 0 then return REPO_ROOT .. "/" .. gline end
    end
    if DEBUG then io.stderr:write("[foam-embed] no match in path-like search for '"..basename.."'\n") end
    return nil
  end

  -- try exact basename match, case-insensitive across parent roots
  local esc = escape_shell_single_quotes(basename)
  -- early git fallback to prefer tracked files (faster and more reliable in Quarto env)
  if REPO_ROOT and #REPO_ROOT > 0 then
    -- prefer exact filename match (avoid substring matches like MOC-defining-philanthropy.md)
    local git_cmd = "git -C " .. REPO_ROOT .. " ls-files | grep -i -m 1 -E '(^|/)" .. esc .. "(\\.md|\\.qmd)?$'"
    if DEBUG then io.stderr:write("[foam-embed] GIT CMD: " .. git_cmd .. "\n") end
    local gh = io.popen(git_cmd)
    local gline = nil
    if gh then gline = gh:read("*l"); gh:close() end
    if DEBUG then io.stderr:write("[foam-embed] GIT OUT: " .. tostring(gline) .. "\n") end
    if gline and #gline > 0 then return REPO_ROOT .. "/" .. gline end
  end
  local search_roots = {".", "..", "../..", "../../.."}  if REPO_ROOT and #REPO_ROOT > 0 then table.insert(search_roots, 1, REPO_ROOT) end  for _, root in ipairs(search_roots) do
    local cmd1 = "find " .. root .. " -type f \\(-iname '" .. esc .. ".md' -o -iname '" .. esc .. ".qmd'\\) 2>/dev/null | sed -n '1p'"
    if DEBUG then io.stderr:write("[foam-embed] CMD: " .. cmd1 .. "\n") end
    local fh1 = io.popen(cmd1)
    local p = nil
    if fh1 then p = fh1:read("*l"); fh1:close() end
    if DEBUG then io.stderr:write("[foam-embed] OUT: " .. tostring(p) .. "\n") end
    if p and #p > 0 then return p end
  end

  -- fallback: fuzzy match anywhere in name across parent roots
  for _, root in ipairs(search_roots) do
    local cmd2 = "find " .. root .. " -type f \\(-iname '*" .. esc .. "*.md' -o -iname '*" .. esc .. "*.qmd'\\) 2>/dev/null | sed -n '1p'"
    if DEBUG then io.stderr:write("[foam-embed] CMD: " .. cmd2 .. "\n") end
    local fh2 = io.popen(cmd2)
    local p = nil
    if fh2 then p = fh2:read("*l"); fh2:close() end
    if DEBUG then io.stderr:write("[foam-embed] OUT: " .. tostring(p) .. "\n") end
    if p and #p > 0 then return p end
  end

  -- fallback: use git ls-files to find tracked files (more reliable in project context)
  if REPO_ROOT and #REPO_ROOT > 0 then
    -- prefer exact filename match (avoid substring matches like MOC-defining-philanthropy.md)
    local git_cmd = "git -C " .. REPO_ROOT .. " ls-files | grep -i -m 1 -E '(^|/)" .. esc .. "(\\.md|\\.qmd)?$'"
    if DEBUG then io.stderr:write("[foam-embed] GIT CMD: " .. git_cmd .. "\n") end
    local gh = io.popen(git_cmd)
    local gline = nil
    if gh then gline = gh:read("*l"); gh:close() end
    if DEBUG then io.stderr:write("[foam-embed] GIT OUT: " .. tostring(gline) .. "\n") end
    if gline and #gline > 0 then
      return REPO_ROOT .. "/" .. gline
    end
  end

  return nil
end
end


-- Replace string with external extension command
function ReplaceEmbedName(EmbedName)




 -----------------------------
-- Helper to extract content between headers
-- local function get_section_from_file(filename, section_title)
--     local f = io.open(filename, "r")
--     if not f then return nil end
--     local content = f:read("*all")
--     f:close()

--     -- Search for the section heading (e.g., ## Section Title)
--     -- This uses a basic regex to find the start of the section 
--     -- and captures until the next heading of equal or higher level.
--     local pattern = "\n(#+ " .. section_title .. ".-)\n#+"
--     local section_content = content:match(pattern)
    
--     -- If not found at the end of the file, try matching until the end
--     if not section_content then
--         pattern = "\n(#+ " .. section_title .. ".*)"
--         section_content = content:match(pattern)
--     end
    
--     return section_content or content
-- end

-- function Image(el)
--     -- Identify Foam/Obsidian wikilinks
--     if el.src:match("^%[%[") and el.src:match("%]%]$") then
--         local raw_path = el.src:match("^%[%[(.*)%]%]$")
--         local filename, section = raw_path:match("([^#]+)#?([^#]*)")

--         -- Ensure filename has .md extension
--         if not filename:match("%.md$") then
--             filename = filename .. ".md"
--         end

--         if section ~= "" then
--             -- For sections, we manually read and return a RawBlock
--             -- because native includes don't support # anchors yet.
--             local content = get_section_from_file(filename, section)
--             if content then
--                 return pandoc.RawBlock('markdown', content)
--             end
--         else
--             -- For full file includes, use the standard shortcode
--             return pandoc.RawBlock('markdown', '{{< include ' .. filename .. ' >}}')
--         end
--     end
--     return el
-- end
