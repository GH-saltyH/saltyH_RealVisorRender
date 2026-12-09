"""List (and optionally remove) settings_mats.ini [CUSTOM_SHADER] keys the app no longer reads.

LEGACY-5 (TRAIL_REVIEW3 section 265e). material_settings.lua loads a [CUSTOM_SHADER] key only when it is a default in
realvisor.lua's RUNTIME table AND starts with RAIN_VISOR_LAYER_ / RAIN_VISOR_OPTICS_ (st.isRuntimeKey). Any other key in
that section is never read; save() keeps it forever because it only adds keys. This tool removes exactly those keys.
[MESH:*] material sections and [META] are left alone.

    python docs/tools/prune_settings_mats.py --ini "D:/Games/Assetto Corsa/apps/lua/RealVisor/settings_mats.ini"
    python docs/tools/prune_settings_mats.py --ini ... --apply      # writes <ini>.bak-<time> first

Default is a dry run. Run it with the game closed (the app rewrites the file on save).
"""
import argparse, json, re, shutil, sys, time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PREFIX = re.compile(r'^RAIN_VISOR_(?:LAYER|OPTICS)_')


def runtime_defaults(lua_path):
    """Keys of the RUNTIME = { ... } table at depth 1 of the cfg table."""
    lines = lua_path.read_text(encoding='utf-8-sig').split('\n')
    start = next(i for i, l in enumerate(lines) if re.match(r'^    RUNTIME = \{\s*(--.*)?$', l))
    keys, depth = set(), 0
    for l in lines[start + 1:]:
        code = re.sub(r'--.*', '', re.sub(r"'[^']*'|\"[^\"]*\"", '""', l))
        if depth == 0:
            if re.match(r'^    \}', l):
                break
            # several keys may share a line: 'A = 1, B = 2,'
            keys.update(re.findall(r'(?:^|,)\s*([A-Z][A-Z0-9_]*)\s*=(?!=)', code))
        depth += code.count('{') - code.count('}')
    return keys


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--ini', type=Path, default=ROOT / 'settings_mats.ini')
    p.add_argument('--lua', type=Path, default=ROOT / 'realvisor.lua')
    p.add_argument('--apply', action='store_true', help='remove the keys (after a timestamped backup)')
    args = p.parse_args()
    defaults = runtime_defaults(args.lua)
    raw = args.ini.read_bytes()
    text = raw.decode('utf-8-sig')
    nl = '\r\n' if '\r\n' in text else '\n'
    lines = text.split(nl)
    section, keep, dead, live = None, [], [], 0
    for l in lines:
        m = re.match(r'^\s*\[([^\]]+)\]\s*$', l)
        if m:
            section = m.group(1)
        elif section == 'CUSTOM_SHADER':
            k = re.match(r'^\s*([^=;#\s][^=]*?)\s*=', l)
            if k:
                key = k.group(1)
                if PREFIX.match(key) and key in defaults:
                    live += 1
                else:
                    dead.append(key)
                    continue
        keep.append(l)
    report = dict(ini=str(args.ini), runtimeDefaults=len(defaults), customShaderLive=live, unreadKeys=len(dead),
                  keys=sorted(dead), applied=False)
    if args.apply and dead:
        backup = args.ini.with_name(args.ini.name + '.bak-' + time.strftime('%Y%m%d-%H%M%S'))
        shutil.copy2(args.ini, backup)
        out = nl.join(keep)
        args.ini.write_bytes((b'\xef\xbb\xbf' if raw.startswith(b'\xef\xbb\xbf') else b'') + out.encode('utf-8'))
        report.update(applied=True, backup=str(backup))
    print(json.dumps(report, indent=2))
    return 0


if __name__ == '__main__':
    sys.exit(main())
