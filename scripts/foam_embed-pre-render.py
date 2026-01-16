import os
import re
from pathlib import Path

# 1. Configuration: Get project root from Quarto or current dir
PROJECT_ROOT = Path(os.environ.get("QUARTO_PROJECT_DIR", os.getcwd()))

# Regex: ![[filename#section|alias]]
EMBED_PATTERN = re.compile(r'!\[\[([^#\]|]+)(#[^\]|]*)?(?:\|[^\]]*)?\]\]')

def build_file_map(root_dir):
    """Crawl project to map filenames to their absolute system paths."""
    file_map = {}
    # Search for all markdown-related files in the project
    for ext in ['*.md', '*.qmd']:
        for path in root_dir.rglob(ext):
            # Map the filename (without extension) to the absolute path
            # Example: 'meeting-notes' -> '/Users/me/project/vault/meeting-notes.md'
            file_map[path.stem] = path.absolute()
    return file_map

def process_file(file_path, file_map):
    with open(file_path, 'r', encoding='utf-8') as f:
        content = f.read()

    def replace_with_external(match):
        note_stem = match.group(1).strip()
        section = match.group(2) or ""
        
        # Check if the note exists in our project map
        if note_stem in file_map:
            actual_path = file_map[note_stem]
            shortcode = f'{{{{< external {actual_path}{section} >}}}}'
            print(f"[RESOLVED] {note_stem} -> {actual_path}")
            return shortcode
        else:
            print(f"[WARNING] Could not find file for embed: ![[{note_stem}]]")
            return match.group(0) # Leave it alone if not found

    new_content = EMBED_PATTERN.sub(replace_with_external, content)

    with open(file_path, 'w', encoding='utf-8') as f:
        f.write(new_content)

if __name__ == "__main__":
    # Scan project first to find where all notes are located
    print(f"--- Scanning Project Root: {PROJECT_ROOT} ---")
    project_files = build_file_map(PROJECT_ROOT)
    
    # Get files Quarto is currently rendering
    input_files_raw = os.environ.get("QUARTO_PROJECT_INPUT_FILES", "")
    if input_files_raw:
        files = input_files_raw.splitlines()
        for f in files:
            if f.endswith((".qmd", ".md")):
                process_file(f, project_files)



# #!/usr/bin/env python3
# # -*- coding: utf-8 -*-
# """
# Pandoc filter (using pandocfilters) to replace Foam-style embeddings

#     ![[path/to/file.md#section-id]]

# with Quarto's `external` shortcode:

#     {{< external path/to/file.md#section-id >}}

# This implementation uses `pandocfilters` and operates on the raw JSON AST
# so it is robust to Pandoc elements that Panflute may not understand
# (e.g. Figure). Run by Quarto as a Pandoc filter (the script is executable).
# """

# from __future__ import annotations

# import re
# import sys
# import os
# import subprocess

# try:
#     from pandocfilters import toJSONFilter, Str, RawInline
# except Exception as e:
#     sys.stderr.write(
#         "pandocfilters is required. Install with: pip install pandocfilters\n"
#     )
#     raise

# FOAM_EMBED_RE = re.compile(r"!\[\[([^\]]+?)\]\]")

# # Supported markdown extensions to resolve when a bare name is used
# _SUPPORTED_EXT = ['.md', '.markdown', '.qmd']
# # Directories to skip when searching
# _SKIP_DIRS = {'.git', 'node_modules', '.venv', '__pycache__', '.ipynb_checkpoints'}
# # Cache resolved basenames to avoid repeated filesystem scans
# _RESOLUTION_CACHE: dict[str, str] = {}


# def _find_note_path(basename, roots):
#     """Search recursively under each dir in `roots` for files with base `basename`
#     and one of the supported extensions. Returns the first best relative path or None.
#     """
#     # cached
#     if basename in _RESOLUTION_CACHE:
#         return _RESOLUTION_CACHE[basename]

#     candidates = []
#     for root in roots:
#         if not root:
#             continue
#         for dirpath, dirnames, filenames in os.walk(root):
#             # mutate dirnames in-place to skip some directories
#             dirnames[:] = [d for d in dirnames if d not in _SKIP_DIRS]
#             for fn in filenames:
#                 name, ext = os.path.splitext(fn)
#                 if name == basename and ext.lower() in _SUPPORTED_EXT:
#                     candidates.append(os.path.join(dirpath, fn))
#         if candidates:
#             # stop at first root that yields candidates
#             break

#     if not candidates:
#         _RESOLUTION_CACHE[basename] = None
#         return None

#     # Prefer candidates with "shorter" relative path (heuristic)
#     candidates.sort(key=lambda p: (len(os.path.relpath(p, root).split(os.sep)), p))
#     best = candidates[0]
#     # Return absolute path for deterministic relpath computation later
#     abs_best = os.path.abspath(best)
#     _RESOLUTION_CACHE[basename] = abs_best
#     return abs_best

# def _resolve_target(target, cwd):
#     """Given a Foam target like `name`, `path/name`, or `name#section`,
#     return a path suitable for the `external` shortcode, e.g.
#     `path/to/name.md#section` where possible. If resolution fails, return
#     the original target unchanged.
#     """
#     # Don't try to resolve complex targets (contain whitespace or multiple refs)
#     if not target or re.search(r"\s", target):
#         return target

#     if '#' in target:
#         filepart, fragment = target.split('#', 1)
#         fragment = fragment.strip()
#     else:
#         filepart, fragment = target, None

#     filepart = filepart.strip()

#     # If contains a path separator, try direct resolution (with extensions)
#     if os.path.sep in filepart or '/' in filepart:
#         # Normalize slashes
#         norm = filepart.replace('/', os.sep)
#         if os.path.exists(norm):
#             resolved = os.path.relpath(norm, cwd).replace(os.sep, '/')
#             return resolved + (('#' + fragment) if fragment else '')
#         # Try appending supported extensions
#         for ext in _SUPPORTED_EXT:
#             cand = norm + ext
#             if os.path.exists(cand):
#                 resolved = os.path.relpath(cand, cwd).replace(os.sep, '/')
#                 return resolved + (('#' + fragment) if fragment else '')
#         # fallback: return original
#         return target

#     # Bare name: search for a matching note in several candidate roots
#     roots = [cwd]

#     # Try to detect the repository root via git if available
#     try:
#         git = subprocess.run(['git', 'rev-parse', '--show-toplevel'], cwd=cwd, capture_output=True, text=True, check=True)
#         git_root = git.stdout.strip()
#         if git_root and git_root not in roots:
#             roots.append(git_root)
#     except Exception:
#         git_root = None

#     # Also try a few ancestor directories of cwd
#     parent = cwd
#     for _ in range(3):
#         parent = os.path.dirname(parent)
#         if parent and parent not in roots:
#             roots.append(parent)

#     # Search for the basename under candidate roots
#     resolved_abs = _find_note_path(filepart, roots)
#     if resolved_abs:
#         resolved = os.path.relpath(resolved_abs, cwd).replace(os.sep, '/')
#         return resolved + (('#' + fragment) if fragment else '')

#     # If not found, try with explicit extensions appended (rare case)
#     for ext in _SUPPORTED_EXT:
#         resolved_abs = _find_note_path(filepart + ext, roots)
#         if resolved_abs:
#             resolved = os.path.relpath(resolved_abs, cwd).replace(os.sep, '/')
#             return resolved + (('#' + fragment) if fragment else '')

#     # Not resolved; return original target
#     return target


# def replace_foam_embeds(key, value, format, meta):
#     # Operate only on Str nodes
#     if key != 'Str':
#         return None

#     text = value
#     matches = list(FOAM_EMBED_RE.finditer(text))
#     if not matches:
#         return None

#     result = []
#     last = 0
#     cwd = os.getcwd()

#     for m in matches:
#         if m.start() > last:
#             pre = text[last:m.start()]
#             if pre:
#                 result.append(Str(pre))

#         target_raw = m.group(1).strip()

#         # Resolve to full path if possible (no file creation performed)
#         resolved = _resolve_target(target_raw, cwd)

#         shortcode = '{{< external ' + resolved + ' >}}'
#         result.append(RawInline('markdown', shortcode))

#         last = m.end()

#     if last < len(text):
#         tail = text[last:]
#         if tail:
#             result.append(Str(tail))

#     return result

# if __name__ == '__main__':
#     toJSONFilter(replace_foam_embeds)

# #!/usr/bin/env python3
# import re, sys, os, argparse
# from pathlib import Path

# WIKI_RE = re.compile(r'!\[\[([^\]]+)\]\]')

# def read_frontmatter_title_aliases(path):
#     text = path.read_text(encoding='utf-8', errors='ignore')
#     m = re.match(r'^---\n(.*?)\n---\n', text, re.S)
#     title = aliases = None
#     if m:
#         fm = m.group(1)
#         t = re.search(r'^\s*title\s*:\s*(.+)$', fm, re.M)
#         if t:
#             title = t.group(1).strip().strip('"\'')
#         a = re.search(r'^\s*aliases\s*:\s*\[?(.+?)\]?\s*$', fm, re.M | re.S)
#         if a:
#             # simple split, works for plain lists
#             aliases = [x.strip().strip('"\'- ') for x in re.split(r'[\n,]', a.group(1)) if x.strip()]
#     return title, aliases or []

# def build_index(vault_root, exts=('.md', '.qmd')):
#     vault_root = Path(vault_root)
#     idx = {}
#     files = list(vault_root.rglob('*'))
#     for p in files:
#         if p.suffix.lower() in exts:
#             key_basename = p.stem.lower()
#             idx.setdefault(key_basename, []).append(p)
#             title, aliases = read_frontmatter_title_aliases(p)
#             if title:
#                 idx.setdefault(title.lower(), []).append(p)
#             for a in aliases:
#                 idx.setdefault(a.lower(), []).append(p)
#     return idx

# def resolve_target(name, index):
#     # name might be "path/to/note" or "note"
#     if '/' in name:
#         # treat as relative path: try with extensions
#         for ext in ('', '.md', '.qmd'):
#             cand = Path(name + ext)
#             if cand.exists():
#                 return cand
#     cands = index.get(name.lower(), [])
#     return cands[0] if cands else None

# def replace_in_text(text, src_path, index):
#     def repl(m):
#         inner = m.group(1)
#         if '#' in inner:
#             name, anchor = inner.split('#', 1)
#             anchor = '#' + anchor
#         else:
#             name, anchor = inner, ''
#         target = resolve_target(name, index)
#         if not target:
#             print(f'Warning: cannot resolve {name} in {src_path}', file=sys.stderr)
#             return m.group(0)
#         rel = os.path.relpath(target, start=os.path.dirname(src_path))
#         # keep as /-prefixed path if desired: e.g. /{vault_relative}
#         return '{{< external {}{} >}}'.format(rel.replace(os.sep, '/'), anchor)
#     return WIKI_RE.sub(repl, text)

# def main():
#     ap = argparse.ArgumentParser()
#     ap.add_argument('--vault', required=True)
#     ap.add_argument('--input', required=True)
#     ap.add_argument('--inplace', action='store_true')
#     ap.add_argument('--output')
#     args = ap.parse_args()
#     index = build_index(args.vault)
#     src = Path(args.input)
#     text = src.read_text(encoding='utf-8')
#     new = replace_in_text(text, str(src), index)
#     if args.inplace:
#         src.write_text(new, encoding='utf-8')
#         print(f'Updated {src}')
#     else:
#         out = Path(args.output or (str(src) + '.resolved'))
#         out.write_text(new, encoding='utf-8')
#         print(f'Wrote {out}')

# if __name__ == '__main__':
#     main()