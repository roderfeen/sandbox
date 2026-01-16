-- -- foam-embed.lua
-- -- Pandoc Lua filter to expand Foam/Obsidian-style embeddings ![[file]] and ![[file#heading]]
-- -- Usage: add this filter to your Quarto project (e.g., _quarto.yml: filters: - dev/filters/foam-embed.lua)

-- local wrap_option = false
-- local DEBUG = false
-- local REPO_ROOT = nil

-- -- Early repo root detection and env debug flag (helps when Pandoc(doc) hasn't run yet)
-- do
--   local fh = io.popen("git rev-parse --show-toplevel 2>/dev/null")
--   if fh then
--     local r = fh:read("*l")
--     fh:close()
--     if r and #r > 0 then REPO_ROOT = r end
--   end
--   local env = os.getenv('FOAM_EMBED_DEBUG')
--   if env == '1' or env == 'true' then DEBUG = true end
--   if DEBUG then io.stderr:write("[foam-embed] early-detection: repo_root=" .. tostring(REPO_ROOT) .. ", env_debug="..tostring(env).."\n") end
-- end

-- local function slugify(s)
--   s = (s or "")
--   s = s:lower()
--   s = s:gsub("%s+", "-")
--   s = s:gsub("[^%w%-]", "")
--   s = s:gsub("-+", "-")
--   s = s:gsub("^%-", ""):gsub("%-$", "")
--   return s
-- end

-- local function read_file(path)
--   local f = io.open(path, "r")
--   if not f then return nil end
--   local content = f:read("*a")
--   f:close()
--   return content
-- end

-- local function fetch_via_mediabag(uri)
--   if not pandoc.mediabag or not pandoc.mediabag.fetch then return nil end
--   local ok, mt_or_err, content = pcall(function() return pandoc.mediabag.fetch(uri) end)
--   if not ok then return nil end
--   -- pandoc.mediabag.fetch returns (mime, contents) when successful, or nil when not found
--   if content then return content end
--   if type(mt_or_err) == 'string' and mt_or_err ~= '' then
--     -- sometimes returns (mime, contents) where mime is first return, contents second
--     return content
--   end
--   return nil
-- end


-- local function escape_shell_single_quotes(s)
--   return (s:gsub("'", "'\\''"))
-- end

-- local function find_file(basename)
--   -- If path looks like it has directories or extension, try it directly first
--   if basename:find("/") or basename:match("%.md$") or basename:match("%.qmd$") then
--     local path = basename
--     -- if no extension provided, try .md then .qmd; if extension provided, try it directly
--     if not (path:match("%.md$") or path:match("%.qmd$")) then
--       local cand1 = path .. ".md"
--       local f1 = io.open(cand1, "r")
--       if f1 then f1:close(); return cand1 end
--       local cand2 = path .. ".qmd"
--       local f2 = io.open(cand2, "r")
--       if f2 then f2:close(); return cand2 end
--     else
--       local f = io.open(path, "r")
--       if f then f:close(); return path end
--     end

--     -- try relative find across a few parent roots (repo layout)
--     local search_roots = {".", "..", "../..", "../../.."}    if REPO_ROOT and #REPO_ROOT > 0 then table.insert(search_roots, 1, REPO_ROOT) end    for _, root in ipairs(search_roots) do
--       -- build command and optionally log it
--       local cmd = "find " .. root .. " -type f -path '*" .. escape_shell_single_quotes(basename) .. "*' \\(-iname '*.md' -o -iname '*.qmd'\\) 2>/dev/null | sed -n '1p'"
--       if DEBUG then io.stderr:write("[foam-embed] CMD: " .. cmd .. "\n") end
--       local fh = io.popen(cmd)
--       local p = nil
--       if fh then p = fh:read("*l"); fh:close() end
--       if DEBUG then io.stderr:write("[foam-embed] OUT: " .. tostring(p) .. "\n") end
--       if p and #p > 0 then return p end
--     end
--     -- try git ls-files here as an early fallback for tracked files
--     if REPO_ROOT and #REPO_ROOT > 0 then
--       local esc = escape_shell_single_quotes(basename)
--       local git_cmd = "git -C " .. REPO_ROOT .. " ls-files | grep -i -m 1 '" .. esc .. "'"
--       if DEBUG then io.stderr:write("[foam-embed] GIT CMD: " .. git_cmd .. "\n") end
--       local gh = io.popen(git_cmd)
--       local gline = nil
--       if gh then gline = gh:read("*l"); gh:close() end
--       if DEBUG then io.stderr:write("[foam-embed] GIT OUT: " .. tostring(gline) .. "\n") end
--       if gline and #gline > 0 then return REPO_ROOT .. "/" .. gline end
--     end
--     if DEBUG then io.stderr:write("[foam-embed] no match in path-like search for '"..basename.."'\n") end
--     return nil
--   end

--   -- try exact basename match, case-insensitive across parent roots
--   local esc = escape_shell_single_quotes(basename)
--   -- early git fallback to prefer tracked files (faster and more reliable in Quarto env)
--   if REPO_ROOT and #REPO_ROOT > 0 then
--     -- prefer exact filename match (avoid substring matches like MOC-defining-philanthropy.md)
--     local git_cmd = "git -C " .. REPO_ROOT .. " ls-files | grep -i -m 1 -E '(^|/)" .. esc .. "(\\.md|\\.qmd)?$'"
--     if DEBUG then io.stderr:write("[foam-embed] GIT CMD: " .. git_cmd .. "\n") end
--     local gh = io.popen(git_cmd)
--     local gline = nil
--     if gh then gline = gh:read("*l"); gh:close() end
--     if DEBUG then io.stderr:write("[foam-embed] GIT OUT: " .. tostring(gline) .. "\n") end
--     if gline and #gline > 0 then return REPO_ROOT .. "/" .. gline end
--   end
--   local search_roots = {".", "..", "../..", "../../.."}  if REPO_ROOT and #REPO_ROOT > 0 then table.insert(search_roots, 1, REPO_ROOT) end  for _, root in ipairs(search_roots) do
--     local cmd1 = "find " .. root .. " -type f \\(-iname '" .. esc .. ".md' -o -iname '" .. esc .. ".qmd'\\) 2>/dev/null | sed -n '1p'"
--     if DEBUG then io.stderr:write("[foam-embed] CMD: " .. cmd1 .. "\n") end
--     local fh1 = io.popen(cmd1)
--     local p = nil
--     if fh1 then p = fh1:read("*l"); fh1:close() end
--     if DEBUG then io.stderr:write("[foam-embed] OUT: " .. tostring(p) .. "\n") end
--     if p and #p > 0 then return p end
--   end

--   -- fallback: fuzzy match anywhere in name across parent roots
--   for _, root in ipairs(search_roots) do
--     local cmd2 = "find " .. root .. " -type f \\(-iname '*" .. esc .. "*.md' -o -iname '*" .. esc .. "*.qmd'\\) 2>/dev/null | sed -n '1p'"
--     if DEBUG then io.stderr:write("[foam-embed] CMD: " .. cmd2 .. "\n") end
--     local fh2 = io.popen(cmd2)
--     local p = nil
--     if fh2 then p = fh2:read("*l"); fh2:close() end
--     if DEBUG then io.stderr:write("[foam-embed] OUT: " .. tostring(p) .. "\n") end
--     if p and #p > 0 then return p end
--   end

--   -- fallback: use git ls-files to find tracked files (more reliable in project context)
--   if REPO_ROOT and #REPO_ROOT > 0 then
--     -- prefer exact filename match (avoid substring matches like MOC-defining-philanthropy.md)
--     local git_cmd = "git -C " .. REPO_ROOT .. " ls-files | grep -i -m 1 -E '(^|/)" .. esc .. "(\\.md|\\.qmd)?$'"
--     if DEBUG then io.stderr:write("[foam-embed] GIT CMD: " .. git_cmd .. "\n") end
--     local gh = io.popen(git_cmd)
--     local gline = nil
--     if gh then gline = gh:read("*l"); gh:close() end
--     if DEBUG then io.stderr:write("[foam-embed] GIT OUT: " .. tostring(gline) .. "\n") end
--     if gline and #gline > 0 then
--       return REPO_ROOT .. "/" .. gline
--     end
--   end

--   return nil
-- end

-- local function get_file_contents(basename)
--   -- Try direct mediabag fetch (Quarto can resolve project resources)
--   local c = fetch_via_mediabag(basename)
--   if c then
--     if DEBUG then io.stderr:write("[foam-embed] fetched via mediabag: "..basename.."\n") end
--     return nil, c
--   end

--   -- try with .md and .qmd extensions if not provided
--   if not basename:match('%.md$') and not basename:match('%.qmd$') then
--     local try_md = basename .. '.md'
--     c = fetch_via_mediabag(try_md)
--     if c then if DEBUG then io.stderr:write("[foam-embed] fetched via mediabag: "..try_md.."\n") end; return nil, c end
--     local try_qmd = basename .. '.qmd'
--     c = fetch_via_mediabag(try_qmd)
--     if c then if DEBUG then io.stderr:write("[foam-embed] fetched via mediabag: "..try_qmd.."\n") end; return nil, c end
--   end

--   -- fallback: find file on filesystem using find_file and read it
--   local path = find_file(basename)
--   if not path then return nil, nil end
--   local content = read_file(path)
--   return path, content
-- end

-- local function slug_variants(s)
--   s = s or ""
--   local v = {}
--   local s_low = s:lower()
--   v[#v+1] = slugify(s)
--   v[#v+1] = s_low
--   v[#v+1] = s_low:gsub("[%W_]+", "")
--   v[#v+1] = s_low:gsub("%s+", "-")
--   return v
-- end

-- local function matches_fragment(title, fragment)
--   local frag = tostring(fragment or ""):lower()
--   if frag == "" then return false end
--   -- explicit header id {#id}
--   local explicit = title:match("{#([^}]+)}")
--   if explicit and explicit:lower() == frag then return true, "header-id", explicit end
--   -- exact title match (case-insensitive)
--   if title:lower() == frag then return true, "title-exact", title end
--   -- slug match
--   if slugify(title) == frag then return true, "slug", slugify(title) end
--   -- other variants
--   local vars = slug_variants(title)
--   for _, vv in ipairs(vars) do if vv == frag then return true, "slug-variant", vv end end
--   return false
-- end

-- local function extract_section(text, fragment)
--   if not fragment or fragment == "" then return text end
--   local lines = {}
--   for line in text:gmatch("([^\n]*)\n?") do table.insert(lines, line) end

--   -- block reference (Obsidian style ^id)
--   if fragment:match("^%^") then
--     local bid = fragment:sub(2)
--     for i = 1, #lines do
--       if lines[i]:find("%^{".."?"..bid) or lines[i]:find("%^"..bid) then
--         local start = i
--         -- expand backwards to paragraph start
--         while start > 1 and lines[start-1] ~= "" and not lines[start-1]:match('^%s*#') do start = start - 1 end
--         local j = i
--         while j <= #lines and lines[j] ~= "" and not lines[j]:match('^%s*#') do j = j + 1 end
--         local seg = {}
--         for k = start, j-1 do table.insert(seg, lines[k]) end
--         if DEBUG then io.stderr:write("[foam-embed] fragment match: '"..fragment.."' matched block ref at line "..i.."\n") end
--         return table.concat(seg, "\n")
--       end
--     end
--     return nil
--   end

--   local frag_norm = tostring(fragment or ""):lower()

--   -- search headers for exact/slug/id matches
--   for i = 1, #lines do
--     local hashes, title = lines[i]:match('^(%s*#+)%s*(.-)%s*$')
--     if hashes then
--       local level = (#hashes:gsub('[^#]',''))
--       local ok, method, matched = matches_fragment(title, frag_norm)
--       if ok then
--         local start = i
--         local j = start + 1
--         while j <= #lines do
--           local hashes2 = lines[j]:match('^(%s*#+)')
--           if hashes2 then
--             local level2 = (#hashes2:gsub('[^#]',''))
--             if level2 <= level then break end
--           end
--           j = j + 1
--         end
--         local seg = {}
--         for k = start, j-1 do table.insert(seg, lines[k]) end
--         if DEBUG then io.stderr:write("[foam-embed] fragment match: '"..fragment.."' matched header '"..title.."', method="..tostring(method).."\n") end
--         return table.concat(seg, "\n")
--       end
--     end
--   end

--   -- fallback: loose slug match
--   for i = 1, #lines do
--     local hashes, title = lines[i]:match('^(%s*#+)%s*(.-)%s*$')
--     if hashes then
--       local id = slugify(title)
--       if id == frag_norm then
--         local start = i
--         local startlevel = (#hashes:gsub('[^#]',''))
--         local j = start + 1
--         while j <= #lines do
--           local hashes2 = lines[j]:match('^(%s*#+)')
--           if hashes2 then
--             local level2 = (#hashes2:gsub('[^#]',''))
--             if level2 <= startlevel then break end
--           end
--           j = j + 1
--         end
--         local seg = {}
--         for k = start, j-1 do table.insert(seg, lines[k]) end
--         if DEBUG then io.stderr:write("[foam-embed] fragment fallback match: '"..fragment.."' matched header '"..title.."'\n") end
--         return table.concat(seg, "\n")
--       end
--     end
--   end

--   if DEBUG then
--     local seen = {}
--     for i = 1, #lines do
--       local hashes, title = lines[i]:match('^(%s*#+)%s*(.-)%s*$')
--       if hashes then
--         local s = slugify(title)
--         seen[#seen+1] = s .. ' -> ' .. title
--       end
--     end
--     io.stderr:write("[foam-embed] fragment '"..tostring(fragment).."' not found. Candidates: " .. table.concat(seen, ', ') .. "\n")
--   end
--   return nil
-- end

-- local function make_blocks(content, wrap)
--   if wrap then
--     content = "```{=markdown}\n" .. content .. "\n```"
--   end
--   -- prefer Quarto helper if available
--   if quarto and quarto.utils and quarto.utils.string_to_blocks then
--     local ok, blocks = pcall(function() return quarto.utils.string_to_blocks(content) end)
--     if ok and blocks and #blocks > 0 then
--       if DEBUG then io.stderr:write("[foam-embed] parsed content via quarto.utils.string_to_blocks, blocks="..tostring(#blocks).."\n") end
--       return blocks
--     end
--   end
--   -- fallback to pandoc.read (parse markdown to AST)
--   local ok2, doc = pcall(function() return pandoc.read(content, 'markdown') end)
--   if ok2 and doc and doc.blocks then
--     if DEBUG then io.stderr:write("[foam-embed] parsed content via pandoc.read, blocks="..tostring(#doc.blocks).."\n") end
--     return doc.blocks
--   end
--   -- last resort: return raw markdown block so something remains
--   if DEBUG then io.stderr:write("[foam-embed] fallback: returning raw markdown block\n") end
--   return { pandoc.RawBlock('markdown', content) }
-- end

-- local function filter_inlines_keep_text(inlines)
--   local out = {}
--   local dropped = 0
--   for i, il in ipairs(inlines) do
--     -- try to stringify inline; if it's empty, drop it
--     local ok, s = pcall(function() return pandoc.utils.stringify(il) end)
--     local txt = ok and (s or "") or ""
--     if txt ~= "" then
--       table.insert(out, il)
--     else
--       dropped = dropped + 1
--       -- convert some break types to spaces to preserve flow
--       if il.t == 'SoftBreak' then table.insert(out, pandoc.Space()) end
--       if il.t == 'LineBreak' then table.insert(out, pandoc.Str(' ')) end
--       -- otherwise drop empty RawInline and other empty inlines
--     end
--   end
--   if DEBUG and dropped > 0 then io.stderr:write("[foam-embed] filter_inlines_keep_text: dropped "..tostring(dropped).." empty inlines\n") end
--   return out
-- end

-- local function make_inlines(content)
--   local blocks = make_blocks(content, false)
--   local out = {}
--   if blocks and #blocks > 0 then
--     for i=1,#blocks do
--       local b = blocks[i]
--       -- handle paragraph-like and header blocks
--       if b.t == 'Para' or b.t == 'Plain' or b.t == 'Header' then
--         if b.content then
--           for _, il in ipairs(b.content) do table.insert(out, il) end
--         end
--         -- separate blocks with a space to preserve flow when inlining
--         table.insert(out, pandoc.Space())
--       elseif b.t == 'BulletList' or b.t == 'OrderedList' then
--         -- extract text from list items
--         for _, lst in ipairs(b.content or {}) do
--           for _, sub in ipairs(lst or {}) do
--             if sub.t == 'Para' or sub.t == 'Plain' or sub.t == 'Header' then
--               for _, il in ipairs(sub.content) do table.insert(out, il) end
--               table.insert(out, pandoc.Space())
--             end
--           end
--         end
--       elseif b.content then
--         -- fallback: flatten any available inline content
--         for _, il in ipairs(b.content) do table.insert(out, il) end
--         table.insert(out, pandoc.Space())
--       else
--         -- try stringifying other block types (code/raw) into a single Str
--         local ok, s = pcall(function() return pandoc.utils.stringify(b) end)
--         if ok and s and s ~= "" then
--           table.insert(out, pandoc.Str(s))
--           table.insert(out, pandoc.Space())
--         end
--       end
--     end
--     -- drop trailing spacer if present
--     if #out > 0 and out[#out].t == 'Space' then table.remove(out, #out) end
--     local kept = filter_inlines_keep_text(out)
--     if #kept > 0 then return kept end
--   end
--   -- final fallback: return raw markdown inline
--   return { pandoc.RawInline('markdown', content) }
-- end

-- function Pandoc(doc)
--   -- read metadata options (optional)
--   local m = doc.meta
--   if m and m['foam-embed-wrap'] then
--     local val = tostring(m['foam-embed-wrap'])
--     if val == 'true' then wrap_option = true end
--   end
--   if m and m['foam-embed-debug'] then
--     local val = tostring(m['foam-embed-debug'])
--     if val == 'true' then DEBUG = true end
--   end

--   -- try to detect repository root (git) for more reliable searching
--   local fh = io.popen("git rev-parse --show-toplevel 2>/dev/null")
--   if fh then
--     local r = fh:read("*l")
--     fh:close()
--     if r and #r > 0 then REPO_ROOT = r end
--   end
--   if DEBUG then
--     io.stderr:write("[foam-embed] DEBUG enabled. repo_root=" .. tostring(REPO_ROOT) .. "\n")
--   end
-- end

-- -- handle standalone paragraph embeders (only token in paragraph)
-- function Para(el)
--   local inlines = el.content
--   if #inlines == 1 and inlines[1].t == 'Str' then
--     local s = inlines[1].text
--     local target = s:match('^!%[%[(.-)%]%]$')
--     if target then
--       local path, frag = target:match('^(.-)#(.*)$')
--       if not path then path = target end
--       local file, content = get_file_contents(path)
--       if not file and not content then io.stderr:write('[foam-embed] file not found: '..path.."\n"); return nil end
--       if not content and file then content = read_file(file) end
--       if not content then io.stderr:write('[foam-embed] failed to read: '..tostring(file or path).."\n"); return nil end
--       local seg = extract_section(content, frag)
--       if not seg then io.stderr:write('[foam-embed] fragment not found: '..tostring(frag).."\n"); return nil end
--       local blocks = make_blocks(seg, wrap_option)
--       if DEBUG then io.stderr:write("[foam-embed] inserting "..tostring(#blocks).." block(s) for '"..tostring(path or target).."'\n") end
--       return blocks
--     end
--   end
--   -- otherwise leave unchanged
--   return nil
-- end

-- -- handle inline embeddings within paragraphs
-- function Str(el)
--   local s = el.text
--   local target = s:match('^!%[%[(.-)%]%]$')
--   if not target then return nil end
--   local path, frag = target:match('^(.-)#(.*)$')
--   if not path then path = target end
--   local file, content = get_file_contents(path)
--   if not file and not content then io.stderr:write('[foam-embed] file not found: '..path.."\n"); return el end
--   if not content and file then content = read_file(file) end
--   if not content then io.stderr:write('[foam-embed] failed to read: '..tostring(file or path).."\n"); return el end
--   local seg = extract_section(content, frag)
--   if not seg then io.stderr:write('[foam-embed] fragment not found: '..tostring(frag).."\n"); return el end
--   local inlines = make_inlines(seg)
--   if DEBUG then io.stderr:write("[foam-embed] inserting "..tostring(#inlines).." inline(s) for '"..tostring(path or target).."'\n") end
--   if DEBUG then
--     -- log inline types and content for debugging
--     for i, il in ipairs(inlines) do
--       local txt = nil
--       local ok, s = pcall(function() return pandoc.utils.stringify(il) end)
--       if ok then txt = s else txt = '<could not stringify>' end
--       io.stderr:write("[foam-embed] inline["..i.."] type="..tostring(il.t).." text='"..tostring(txt).."'\n")
--     end
--   end
--   return inlines
-- end

-- -- Export helpers for unit testing when run outside pandoc
-- if not pandoc then
--   return {
--     extract_section = extract_section,
--     slugify = slugify,
--     make_blocks = make_blocks,
--     make_inlines = make_inlines
--   }
-- end

local path = require 'pandoc.path'

-- Function to process any image-like element
function Image(el)
  local raw_path = el.src
  if not raw_path then return nil end

  -- DEBUG: Found a potential embed
  io.stderr:write("\n[DEBUG] Processing: " .. raw_path .. "\n")

  -- 1. Separate filename and section/block ID (split at # or ^)
  -- Foam/Obsidian use # for sections and #^ for blocks
  local file_part, section_part = raw_path:match("([^#^]+)([#^].*)")
  if not file_part then 
    file_part = raw_path
    section_part = ""
  end

  -- 2. Clean Wikilink 'alias' syntax (e.g., ![[note|Alias]] -> note)
  file_part = file_part:match("([^|]+)")

  -- 3. Append .md if no extension is present (common in Foam)
  if not file_part:match("%.%w+$") then
    file_part = file_part .. ".md"
    io.stderr:write("  - Appending .md extension\n")
  end

  -- 4. Resolve the Full System Path
  local current_file = os.getenv("PANDOC_SOURCE_FILE")
  local full_path = ""
  
  if current_file then
    local current_dir = path.directory(current_file)
    full_path = path.normalize(path.join({current_dir, file_part}))
    io.stderr:write("  - Current File: " .. current_file .. "\n")
  else
    full_path = file_part
    io.stderr:write("  - WARNING: PANDOC_SOURCE_FILE not found. Using relative path.\n")
  end

  -- 5. Construct the Quarto External shortcode
  local shortcode = '{{< external ' .. full_path .. section_part .. ' >}}'
  io.stderr:write("  - Final Shortcode: " .. shortcode .. "\n")
  
  -- Return as RawInline so Quarto processes it as a shortcode
  return pandoc.RawInline('markdown', shortcode)
end




