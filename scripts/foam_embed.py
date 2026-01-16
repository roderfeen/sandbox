# #!/usr/bin/env python3
# """Expand Foam-style embeds in Markdown files.

# Usage:
#     python dev/scripts/foam_embed.py in.md out.qmd [--wrap]

# This script finds patterns like ![[note]] and ![[note#section]] and replaces them by
# embedding the target note's content (or the target section) inline. By default it
# inserts the raw markdown; with --wrap it places the embedded text inside a
# fenced raw markdown block (```{=markdown} ... ```).

# """

import argparse
from pathlib import Path
from typing import Optional
import re
import sys

EMBED_RE = re.compile(r"!\[\[(.*?)\]\]")


def slugify(s):
    s = s.lower()
    s = re.sub(r"\s+", "-", s)
    s = re.sub(r"[^0-9a-zA-Z\-]", "", s)
    s = re.sub(r"-+", "-", s)
    s = s.strip("-")
    return s


def find_file(basename: str, start: Path = Path('.')) -> Optional[Path]:
    p = Path(basename)
    # Repo root guess (script is in dev/scripts/..), adjust if your layout differs
    repo_root = Path(__file__).resolve().parents[2]

    # Try explicit or relative paths first
    if p.parent != Path('.') or p.suffix == '.md':
        cand = start / p
        if cand.exists():
            return cand
        # try direct file name
        if p.suffix == '':
            cand_alt = start / (str(p) + '.md')
            if cand_alt.exists():
                return cand_alt
        # try relative to repository root
        cand2 = repo_root / p
        if cand2.exists():
            return cand2
        if p.suffix == '':
            cand2alt = repo_root / (str(p) + '.md')
            if cand2alt.exists():
                return cand2alt

    # search for exact basename.md under the input dir and repo root
    name = basename
    if name.endswith('.md'):
        name = name[:-3]
    for f in start.rglob(f"{name}.md"):
        return f
    for f in repo_root.rglob(f"{name}.md"):
        return f

    # fuzzy match
    for f in start.rglob(f"*{name}*.md"):
        return f
    for f in repo_root.rglob(f"*{name}*.md"):
        return f
    return None


def extract_section(text: str, fragment: Optional[str]) -> Optional[str]:
    if not fragment:
        return text
    lines = text.splitlines()
    frag = slugify(fragment)
    start = None
    startlvl = None
    for i, line in enumerate(lines):
        m = re.match(r"^(\s*#{1,6})\s*(.*?)\s*$", line)
        if m:
            level = len(m.group(1).strip())
            title = m.group(2).strip()
            if slugify(title) == frag or title == fragment:
                start = i
                startlvl = level
                break
    if start is None:
        return None
    j = start + 1
    while j < len(lines):
        m = re.match(r"^(\s*#{1,6})\s*(.*?)\s*$", lines[j])
        if m:
            level = len(m.group(1).strip())
            if level <= startlvl:
                break
        j += 1
    return '\n'.join(lines[start:j])


def expand_once(text: str, base_dir: Path, wrap: bool) -> str:
    def repl(match):
        target = match.group(1)
        if '#' in target:
            path, frag = target.split('#', 1)
        else:
            path, frag = target, None
        f = find_file(path, start=base_dir)
        if not f:
            print(f"[foam-embed] file not found: {path}", file=sys.stderr)
            return match.group(0)
        content = f.read_text(encoding='utf8')
        seg = extract_section(content, frag)
        if seg is None:
            print(f"[foam-embed] fragment not found: {frag} in {f}", file=sys.stderr)
            return match.group(0)
        if wrap:
            return "```{=markdown}\n" + seg + "\n```"
        else:
            return seg
    return EMBED_RE.sub(repl, text)


def expand_file(in_path: Path, out_path: Path, wrap: bool):
    text = in_path.read_text(encoding='utf8')
    new = expand_once(text, base_dir=in_path.parent, wrap=wrap)
    out_path.write_text(new, encoding='utf8')


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('input', type=Path)
    p.add_argument('output', type=Path)
    p.add_argument('--wrap', action='store_true', help='Wrap embedded text in a fenced raw markdown block')
    args = p.parse_args()
    if not args.input.exists():
        print('Input does not exist', file=sys.stderr); sys.exit(1)
    expand_file(args.input, args.output, args.wrap)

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