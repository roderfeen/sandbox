-- foam-embed-to-external.lua
-- Quarto/Pandoc Lua filter
-- Replaces Foam-style embeddings like: ![[LFFU#demorree-introduction]]
-- with Quarto external shortcodes:
-- {{< external /absolute/path/to/LFFU.md#demorree-introduction >}}
--
-- Usage:
-- Add to your document or project filters (e.g., in _quarto.yml):
-- filters:
--   - filters/foam-embed-to-external.lua
--
-- Optional metadata to override root search directory:
-- foam_notes_root: /home/user/path/to/repo

local pandoc = pandoc
local io = io
local os = os

-- Repo root detection (cached)
local repo_root = nil

local function get_repo_root_from_meta(meta)
  if meta and meta.foam_notes_root then
    -- meta.foam_notes_root may be a Pandoc value
    if type(meta.foam_notes_root) == 'string' then
      return meta.foam_notes_root
    else
      return pandoc.utils.stringify(meta.foam_notes_root)
    end
  end
  return nil
end

local function get_git_root()
  local f = io.popen('git rev-parse --show-toplevel 2>/dev/null')
  if not f then return nil end
  local s = f:read('*l')
  f:close()
  if s and s ~= '' then return s end
  return nil
end

local function get_cwd()
  return os.getenv('PWD') or io.popen('pwd'):read('*l')
end

local function ensure_md_ext(p)
  if p:match('%.md$') or p:match('%.markdown$') or p:match('%.qmd$') then return p end
  return p .. '.md'

end

local function file_exists(path)
  local f = io.open(path, 'r')
  if f then f:close(); return true end
  return false
end

local function find_file_in_repo(root, name)
  -- Use find to locate the first matching file. Returns absolute path or nil.
  -- Escape double quotes
  local safe_name = name:gsub('"', '\\"')
  local cmd = string.format('find "%s" -type f -name "%s" -print -quit 2>/dev/null', root, safe_name)
  local f = io.popen(cmd)
  if not f then return nil end
  local s = f:read('*l')
  f:close()
  if s and s ~= '' then return s end
  return nil
end

local function resolve_path(target)
  -- target examples:
  -- "LFFU#demorree-introduction"
  -- "300-permanent-notes/LFFU#h"
  -- "/abs/path/to/LFFU.md#h"
  local filepart, anchor = target:match('([^#]+)#?(.*)')
  if anchor == '' then anchor = nil end

  -- If absolute path
  if filepart:sub(1,1) == '/' then
    local fp = ensure_md_ext(filepart)
    if anchor then return fp .. '#' .. anchor else return fp end
  end

  -- if contains a slash, try to resolve relative to repo_root first
  local candidate = filepart
  candidate = ensure_md_ext(candidate)

  if not repo_root then
    repo_root = get_git_root() or get_cwd()
  end

  -- If candidate has subdirs, test repo_root/candidate
  if candidate:find('/') then
    local p = repo_root .. '/' .. candidate
    if file_exists(p) then
      if anchor then return p .. '#' .. anchor else return p end
    end
    -- else fall through to find
  end

  -- Try to find by name in repo
  local found = find_file_in_repo(repo_root, candidate)
  if found then
    if anchor then return found .. '#' .. anchor else return found end
  end

  -- Fallback: assume it's under 300-permanent-notes
  local fallback = repo_root .. '/300-permanent-notes/' .. candidate
  if file_exists(fallback) then
    if anchor then return fallback .. '#' .. anchor else return fallback end
  end

  -- As a last fallback, return the candidate as-is (relative path)
  if anchor then return candidate .. '#' .. anchor else return candidate end
end

-- On reading metadata, allow overriding repo_root
function Meta(meta)
  local root = get_repo_root_from_meta(meta)
  if root and root ~= '' then
    repo_root = root
  end
  return meta
end

-- Helper: read file text
local function read_file_text(path)
  local f = io.open(path, 'r')
  if not f then return nil end
  local content = f:read('*a')
  f:close()
  return content
end

-- Helper: extract blocks for a given resolved path (path#anchor)
local function extract_anchor_blocks(resolved_path)
  local fp, anchor = resolved_path:match('([^#]+)#?(.*)')
  if anchor == '' then anchor = nil end
  if not fp then return nil end
  if not file_exists(fp) then return nil end
  local text = read_file_text(fp)
  if not text then return nil end

  -- If no anchor, include entire file
  if not anchor then
    local doc = pandoc.read(text, 'markdown')
    return doc.blocks
  end

  -- split into lines
  local lines = {}
  for line in text:gmatch('([^\n]*)\n?') do table.insert(lines, line) end

  local start_i, level = nil, nil
  for i2, line2 in ipairs(lines) do
    local h_level, h_text = line2:match('^(#+)%s*(.-)%s*$')
    if h_level and h_text and h_text ~= '' then
      -- check for explicit id {#id}
      local id = h_text:match('%{#([^}]+)%}')
      local clean_text = h_text:gsub('%s*%{#.-%}%s*$', '')
      local normalized = clean_text:lower():gsub('%s+','-')
      if id == anchor or normalized == anchor or clean_text == anchor then
        start_i = i2
        level = #h_level
        break
      end
    end
  end
  if not start_i then return nil end

  local out_lines = {}
  table.insert(out_lines, lines[start_i])
  for j = start_i+1, #lines do
    local h_level_j = lines[j]:match('^(#+)')
    if h_level_j and #h_level_j <= level then break end
    table.insert(out_lines, lines[j])
  end
  local md = table.concat(out_lines, '\n')
  local doc = pandoc.read(md, 'markdown')
  return doc.blocks
end

-- Process Str inlines containing ![[...]] embeddings
function Str(elem)
  local s = elem.text
  local parts = {}
  local pos = 1
  local n = #s
  local found_any = false

  while true do
    local sstart, send, inner = string.find(s, '!%[%[(.-)%]%]', pos)
    if not sstart then break end
    -- text before
    if sstart > pos then
      table.insert(parts, pandoc.Str(string.sub(s, pos, sstart-1)))
    end
    -- resolve inner to absolute path
    local resolved = resolve_path(inner)
    -- build shortcode
    local shortcode = '{{< external ' .. resolved .. ' >}}'
    table.insert(parts, pandoc.RawInline('markdown', shortcode))
    pos = send + 1
    found_any = true
  end

  if not found_any then return nil end

  if pos <= n then
    table.insert(parts, pandoc.Str(string.sub(s, pos)))
  end

  return parts
end

-- Also handle RawInline cases where embedding may be present (e.g., from earlier filters)
function RawInline(elem)
  if elem.format == 'markdown' or elem.format == 'html' then
    local s = tostring(elem.text)
    local parts = {}
    local pos = 1
    local n = #s
    local found_any = false

    while true do
      local sstart, send, inner = string.find(s, '!%[%[(.-)%]%]', pos)
      if not sstart then break end
      if sstart > pos then
        table.insert(parts, pandoc.RawInline('html', string.sub(s, pos, sstart-1)))
      end
      local resolved = resolve_path(inner)
      local shortcode = '{{< external ' .. resolved .. ' >}}'
      table.insert(parts, pandoc.RawInline('html', shortcode))
      pos = send + 1
      found_any = true
    end

    if not found_any then return nil end

    if pos <= n then
      table.insert(parts, pandoc.RawInline('html', string.sub(s, pos)))
    end

    return parts
  end
  return nil
end

-- Handle parsed patterns: Str('![') Link(...) Str(']') inside a paragraph
function Para(elem)
  local inlines = elem.c
  -- Fallback: if the paragraph contains literal Foam embeds like '![[...]]' (stringified),
  -- extract and inline them directly
  local plain = pandoc.utils.stringify(elem)
  local collected = {}
  local found_raw = false
  for inner in plain:gmatch('!%[%[(.-)%]%]') do
    found_raw = true
    local resolved = resolve_path(inner)
    local blocks = extract_anchor_blocks(resolved)
    if blocks then
      for _, bl in ipairs(blocks) do table.insert(collected, bl) end
    else
      table.insert(collected, pandoc.RawBlock('html', '{{< external ' .. resolved .. ' >}}'))
    end
  end
  if found_raw then
    return collected
  end

  local out_blocks = {}
  local buffer = {}
  local i = 1
  while i <= #inlines do
    local a = inlines[i]
    if a.t == 'Str' and a.text == '![' and i+2 <= #inlines then
      local b = inlines[i+1]
      local c = inlines[i+2]
      if b.t == 'Link' and c.t == 'Str' and c.text == ']' then
        -- flush buffer as a Para if non-empty
        if #buffer > 0 then
          table.insert(out_blocks, pandoc.Para(buffer))
          buffer = {}
        end
        -- compute inner text from the Link (e.g., "LFFU#demorree-introduction")
        local inner = pandoc.utils.stringify(b)
        local resolved = resolve_path(inner)
        local shortcode = '{{< external ' .. resolved .. ' >}}'
        -- Try to inline the referenced section: read file and extract anchor
        local function read_file_text(path)
          local f = io.open(path, 'r')
          if not f then return nil end
          local content = f:read('*a')
          f:close()
          return content
        end
        local function extract_anchor_blocks(resolved_path)
          local fp, anchor = resolved_path:match('([^#]+)#?(.*)')
          if anchor == '' then anchor = nil end
          if not fp then return nil end
          if not file_exists(fp) then return nil end
          local text = read_file_text(fp)
          if not text then return nil end

          -- If no anchor, include entire file
          if not anchor then
            local doc = pandoc.read(text, 'markdown')
            return doc.blocks
          end

          -- split into lines
          local lines = {}
          for line in text:gmatch('([^\n]*)\n?') do table.insert(lines, line) end
          local start_i, level = nil, nil
          for i2, line2 in ipairs(lines) do
            local h_level, h_text = line2:match('^(#+)%s*(.-)%s*$')
            if h_level and h_text and h_text ~= '' then
              -- check for explicit id {#id}
              local id = h_text:match('%{#([^}]+)%}')
              local clean_text = h_text:gsub('%s*%{#.-%}%s*$', '')
              local normalized = clean_text:lower():gsub('%s+','-')
              if id == anchor or normalized == anchor or clean_text == anchor then
                start_i = i2
                level = #h_level
                break
              end
            end
          end
          if not start_i then return nil end

          local out_lines = {}
          table.insert(out_lines, lines[start_i])
          for j = start_i+1, #lines do
            local h_level_j = lines[j]:match('^(#+)')
            if h_level_j and #h_level_j <= level then break end
            table.insert(out_lines, lines[j])
          end
          local md = table.concat(out_lines, '\n')
          local doc = pandoc.read(md, 'markdown')
          return doc.blocks
        end

        local blocks = extract_anchor_blocks(resolved)
        if blocks then
          for _, bl in ipairs(blocks) do table.insert(out_blocks, bl) end
        else
          -- fallback: insert shortcode as a raw HTML block so it survives round-trip
          table.insert(out_blocks, pandoc.RawBlock('html', shortcode))
        end
        i = i + 3
      else
        table.insert(buffer, a)
        i = i + 1
      end
    -- Handle RawInline shortcodes like {{< external ... >}}
    elseif a.t == 'RawInline' then
      local txt = a.text or pandoc.utils.stringify(a)
      local inner = tostring(txt):match('{{< external%s+(.-)%s+>}}')
      if inner then
        io.stderr:write('debug: detected shortcode: '..tostring(inner).."\n")
        if #buffer > 0 then
          table.insert(out_blocks, pandoc.Para(buffer))
          buffer = {}
        end
        local resolved = inner
        local blocks = extract_anchor_blocks(resolved)
        if blocks then
          io.stderr:write('debug: extracted ' .. tostring(#blocks) .. ' blocks\n')
          for _, bl in ipairs(blocks) do table.insert(out_blocks, bl) end
        else
          io.stderr:write('debug: no blocks found for '..tostring(resolved) .. '\n')
          table.insert(out_blocks, pandoc.RawBlock('html', '{{< external ' .. resolved .. ' >}}'))
        end
        i = i + 1
      else
        table.insert(buffer, a)
        i = i + 1
      end
    else
      table.insert(buffer, a)
      i = i + 1
    end
  end
  if #buffer > 0 then table.insert(out_blocks, pandoc.Para(buffer)) end

  if #out_blocks == 0 then
    return nil
  elseif #out_blocks == 1 then
    return out_blocks[1]
  else
    return out_blocks
  end
end

-- Remove Rust/HTML commented shortcodes created by earlier passes
function RawBlock(elem)
  if elem.format == 'html' then
    if type(elem.text) == 'string' and elem.text:match('{{< external') then
      return {}
    end
  end
  return nil
end

-- End of filter
