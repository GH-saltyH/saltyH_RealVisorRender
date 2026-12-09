"""Lua block splitter for the legacy removal (docs/RAINFX_LEGACY_REMOVAL_PLAN.md, stage 2).

Tokenises a Lua file (strings, comments, long brackets skipped) and tracks block depth
(function / do / if / repeat open, end / until close). Prints every statement that starts at depth 0 of the main
chunk with its line range, first line, and -- given legacy traces -- whether any function defined inside it was
ever entered.

Usage: python docs/tools/lua_blocks.py realvisor.lua [--min 20] [--dead] [--grep REGEX]
"""
import re, sys, glob
from pathlib import Path

OPEN = {'function', 'do', 'if', 'repeat'}
CLOSE = {'end', 'until'}
TOKEN = re.compile(r'--\[(=*)\[|--[^\n]*|\[(=*)\[|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|[A-Za-z_]\w*|\n|.', re.S)


def tokens(text):
    """yield (line, word) for keywords / identifiers; strings and comments skipped."""
    i, line, n = 0, 1, len(text)
    while i < n:
        m = TOKEN.match(text, i)
        t = m.group(0)
        if t.startswith('--[') and m.group(1) is not None:
            close = ']' + m.group(1) + ']'
            j = text.find(close, m.end()); j = n if j < 0 else j + len(close)
            line += text.count('\n', i, j); i = j; continue
        if t.startswith('[') and m.group(2) is not None:
            close = ']' + m.group(2) + ']'
            j = text.find(close, m.end()); j = n if j < 0 else j + len(close)
            line += text.count('\n', i, j); i = j; continue
        if t == '\n': line += 1
        elif t[0].isalpha() or t[0] == '_': yield line, t
        i = m.end()


def blocks(path):
    """[(start, end, first_line_text)] for statements starting at depth 0."""
    text = Path(path).read_text(encoding='utf-8-sig')
    lines = text.splitlines()
    depth, out, start, last = 0, [], None, 0
    for line, w in tokens(text):
        if depth == 0 and start is None: start = line
        if w in OPEN: depth += 1
        elif w in CLOSE:
            depth -= 1
            if depth < 0: raise SystemExit(f'unbalanced at line {line}')
        if depth == 0 and start is not None and w in CLOSE:
            out.append([start, line]); start = None
        last = line
    # statements without blocks (assignments, calls): split by line gaps between block statements
    res, prev_end = [], 0
    for s, e in out:
        res.append((s, e, lines[s - 1].strip()[:110]))
    if depth != 0: raise SystemExit(f'unbalanced at EOF, depth {depth}')
    return res


TOK2 = re.compile(r'--\[(=*)\[|--[^\n]*|\[(=*)\[|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|[A-Za-z_]\w*'
                  r'|\d[\w.]*|\.\.\.?|[=~<>]=|::|\n|[ \t\r\f\v]+|\S', re.S)
CONT_END = set('+-*/%^,=({[.:<>') | {'..', '==', '~=', '<=', '>=', 'and', 'or', 'not', 'local', 'return', 'then',
                                    'else', 'do', 'in'}
CONT_START = set('+-*/%^,.:)]}=<>') | {'..', '==', '~=', '<=', '>=', 'and', 'or', 'then', 'do', 'end', 'else',
                                      'elseif', 'until', '(', '['}


def statements(path):
    """[(start, end)] of main-chunk statements (block depth 0, bracket depth 0). Comments are not part of them."""
    text = Path(path).read_text(encoding='utf-8-sig')
    toks, i, line, n = [], 0, 1, len(text)
    while i < n:
        m = TOK2.match(text, i); t = m.group(0)
        if t.startswith('--[') and m.group(1) is not None:
            c = ']' + m.group(1) + ']'; j = text.find(c, m.end()); j = n if j < 0 else j + len(c)
            line += text.count('\n', i, j); i = j; continue
        if t.startswith('[') and m.group(2) is not None:
            c = ']' + m.group(2) + ']'; j = text.find(c, m.end()); j = n if j < 0 else j + len(c)
            line += text.count('\n', i, j); toks.append((line, '<str>')); i = j; continue   # at its closing line
        if t == '\n': line += 1
        elif not t.startswith('--') and not t[0] in ' \t\r\f\v':
            toks.append((line, '<str>' if t[0] in '"\'' else t))
        i = m.end()
    out, depth, br, start = [], 0, 0, None
    for k, (ln, t) in enumerate(toks):
        if start is None: start = ln
        if t in OPEN: depth += 1
        elif t in CLOSE: depth -= 1
        elif t in ('(', '{', '['): br += 1
        elif t in (')', '}', ']'): br -= 1
        nxt = toks[k + 1] if k + 1 < len(toks) else None
        if depth == 0 and br == 0 and (nxt is None or nxt[0] > ln) and t not in CONT_END \
                and (nxt is None or nxt[1] not in CONT_START):
            out.append((start, ln)); start = None
    return out

def entered(root=None):
    hits = set()
    for f in glob.glob(str(Path(__file__).resolve().parents[2] / 'tmp/legacy_trace_*.txt')):
        for c, src, line in re.findall(r'^(\d+)\t@(.*):(-?\d+)$', Path(f).read_text(encoding='utf-8', errors='replace'), re.M):
            if src.replace('\\', '/').lower().endswith('/realvisor.lua'): hits.add(int(line))
    return hits


def function_lines(path):
    out = []
    for line, w in tokens(Path(path).read_text(encoding='utf-8-sig')):
        if w == 'function': out.append(line)
    return out


if __name__ == '__main__':
    a = sys.argv[1:]
    path = a[0]
    mn = int(a[a.index('--min') + 1]) if '--min' in a else 0
    rx = re.compile(a[a.index('--grep') + 1]) if '--grep' in a else None
    hits = entered(); fl = function_lines(path)
    for s, e, t in blocks(path):
        fns = [l for l in fl if s <= l <= e]
        live = [l for l in fns if l in hits]
        tag = 'LIVE' if live else ('dead' if fns else '-')
        if e - s + 1 < mn: continue
        if '--dead' in a and tag != 'dead': continue
        if rx and not rx.search(t): continue
        print(f'{s:6d}-{e:6d} {e - s + 1:5d} {tag:4s} fn {len(live)}/{len(fns)}  {t}')
