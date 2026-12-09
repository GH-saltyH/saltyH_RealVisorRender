"""LEGACY-0 (docs/RAINFX_LEGACY_REMOVAL_PLAN.md, stage 0): merge execution traces, list functions never entered.

Input : tmp/legacy_trace_*.txt written by the app (RainFX tab -> 'Legacy trace'); lines '<count>\t<source>:<line>'
        where <line> is Lua's linedefined (the line of the 'function' keyword).
Output: tmp/legacy_trace_report.md (default) -- per Lua file: functions never entered in any trace (name, line,
        estimated size), per-scenario coverage, and how many entries came from files the scan does not know.
Usage : python docs/tools/legacy_trace_report.py [trace files...] [--out path]

The 'never entered' list is a deletion CANDIDATE list, not a verdict (plan section 3): functions reached only by a
scenario that was not recorded (a UI tab never opened, a night / replay case) also appear here.
"""
import re, sys, glob, os
from pathlib import Path
from collections import defaultdict

ROOT = Path(__file__).resolve().parents[2]
DEF = re.compile(r'\bfunction\b')
NAMES = [
    re.compile(r'local\s+function\s+([\w.:]+)'),
    re.compile(r'(?<![\w.])function\s+([\w.:]+)\s*\('),
    re.compile(r'([\w.\[\]\'"]+)\s*=\s*function\b'),
]


def lua_files():
    out = [p for p in ROOT.glob('*.lua')] + list(ROOT.glob('rainfx2/*.lua')) + list(ROOT.glob('docs/**/*.lua'))
    return sorted(set(out))


def strip(line, state):
    """Remove comments and long strings (state: inside a long bracket). Returns code text."""
    code, i = '', 0
    while i < len(line):
        if state['long']:
            j = line.find(state['long'], i)
            if j < 0: return code
            i = j + len(state['long']); state['long'] = None; continue
        m = re.compile(r'--\[(=*)\[|\[(=*)\[|--|"|\'').search(line, i)
        if not m: code += line[i:]; break
        code += line[i:m.start()]
        t = m.group(0)
        if t.startswith('--['):
            state['long'] = ']' + m.group(1) + ']'; i = m.end()
        elif t.startswith('['):
            state['long'] = ']' + m.group(2) + ']'; i = m.end()
        elif t == '--':
            break
        else:
            j = m.end()
            while j < len(line) and line[j] != t:
                j += 2 if line[j] == '\\' else 1
            i = j + 1
    return code


def scan(path):
    """{line: (name, indent)} for every line holding a 'function' keyword."""
    defs, state = {}, {'long': None}
    for n, raw in enumerate(path.read_text(encoding='utf-8-sig', errors='replace').splitlines(), 1):
        code = strip(raw, state)
        if not DEF.search(code): continue
        name = 'anonymous'
        for rx in NAMES:
            m = rx.search(code)
            if m: name = m.group(1); break
        if name == 'anonymous':
            m = re.search(r'(render\.on|render\.onSceneReady|ui\.\w+|pcall|setTimeout|setInterval)\s*\(', code)
            if m: name = 'anonymous in ' + m.group(1)
        defs[n] = (name, len(raw) - len(raw.lstrip()))
    return defs


def sizes(defs, total):
    """Rough size: lines to the next definition at the same or a lower indent."""
    lines = sorted(defs); out = {}
    for k, n in enumerate(lines):
        ind = defs[n][1]; end = total
        for m in lines[k + 1:]:
            if defs[m][1] <= ind: end = m - 1; break
        out[n] = end - n + 1
    return out


def main():
    args = sys.argv[1:]
    out = ROOT / 'tmp/legacy_trace_report.md'
    if '--out' in args:
        i = args.index('--out'); out = Path(args[i + 1]); del args[i:i + 2]
    files = args or sorted(glob.glob(str(ROOT / 'tmp/legacy_trace_*.txt')))
    if not files: sys.exit('no trace files (tmp/legacy_trace_*.txt)')
    hit = defaultdict(int); per = defaultdict(set); unknown = defaultdict(int)
    for f in files:
        label = re.sub(r'^legacy_trace_\d+_\d+_', '', Path(f).stem)
        # file sources only ('<count>\t@path:line'); string chunks (CSP shader binders, load()) span several lines
        for c, src, line in re.findall(r'^(\d+)\t@(.*):(-?\d+)$', Path(f).read_text(encoding='utf-8', errors='replace'), re.M):
            src = src.replace('\\', '/').lower()
            hit[(src, int(line))] += int(c); per[label].add((src, int(line)))
    known = {}
    for p in lua_files():
        known[str(p).replace('\\', '/').lower()] = p
    # sources in traces may be the game folder (symlinked files): match by path tail
    def resolve(src):
        if src in known: return known[src]
        for k, p in known.items():
            rel = str(p.relative_to(ROOT)).replace('\\', '/').lower()
            if src.endswith('/' + rel): return p
        return None
    hits_by_file = defaultdict(set)
    for (src, line), c in hit.items():
        p = resolve(src)
        if p: hits_by_file[p].add(line)
        else: unknown[src] += c
    lines = ['# Legacy trace report', '', f'- traces: {len(files)} ({", ".join(sorted(per))})', '']
    grand = 0
    for p in lua_files():
        text = p.read_text(encoding='utf-8-sig', errors='replace').splitlines()
        defs = scan(p); sz = sizes(defs, len(text)); got = hits_by_file.get(p, set())
        dead = [n for n in sorted(defs) if n not in got]
        if not defs: continue
        rel = p.relative_to(ROOT)
        lines.append(f'## {rel}: {len(dead)} / {len(defs)} never entered')
        lines.append('')
        if not got:
            lines.append('- file never entered in any trace' + (' (not loaded?)' if p.name != 'realvisor.lua' else ''))
            lines.append(''); continue
        lines.append('| line | size | name |'); lines.append('|---|---|---|')
        for n in dead:
            lines.append(f'| {n} | {sz[n]} | {defs[n][0]} |')
        lines.append('')
        grand += len(dead)
    lines.append('## per scenario (distinct functions entered)')
    lines.append('')
    for label in sorted(per): lines.append(f'- {label}: {len(per[label])}')
    if unknown:
        lines += ['', '## sources not in the scan', ''] + [f'- {s}: {c} calls' for s, c in sorted(unknown.items())]
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text('\n'.join(lines) + '\n', encoding='utf-8')
    print(f'{grand} candidate functions -> {out}')


if __name__ == '__main__':
    main()
