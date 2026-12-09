"""Read-only critical installation/asset check. Not a full dependency packager.

LEGACY-4 (TRAIL_REVIEW3 section 265d): the file list is the runtime set (docs/development/runtime_dependencies.json)
plus the assets the app verifies at load. --check-hashes compares the KN5 and the RainFX boundary mask with
texture/RAIN_GEOMETRY/surface.verify, the same contract rainfx2/surface.lua checks in game (the old s152 asset
manifest of the P0 path is gone).
"""
import argparse,hashlib,json,sys
from pathlib import Path

SOURCE=Path(__file__).resolve().parents[2]
def digest(path):
 h=hashlib.sha256()
 with path.open('rb')as f:
  for block in iter(lambda:f.read(1024*1024),b''):h.update(block)
 return h.hexdigest()
def main():
 p=argparse.ArgumentParser(description=__doc__)
 p.add_argument('--root',type=Path,default=SOURCE,help='App folder containing realvisor.lua')
 p.add_argument('--check-hashes',action='store_true',help='Verify the KN5 and boundary mask against surface.verify')
 args=p.parse_args();root=args.root.resolve()
 runtime=json.loads((SOURCE/'docs/development/runtime_dependencies.json').read_text(encoding='utf-8'))['files']
 geo='texture/RAIN_GEOMETRY/';mask='texture/RAINFX_ObjNormal_BoundaryMask.dds'
 model='visors/visor_lando_2025Champion_maxquality_diet_face.kn5'
 required=['manifest.ini','icon.png',model,mask,'texture/GLASS/FX/atlas.verify']+runtime
 required+=[geo+n for n in('du.dds','dv.dds','position.dds','surface_bounds.lua','spawn_sites.dds','surface.verify','spawn.verify')]
 missing=[]
 for name in sorted(set(required)):
  path=root/name
  if not path.is_file():missing.append(name)
  elif path.stat().st_size==0:missing.append(name+' (empty)')
 mismatches=[];verified=0
 if args.check_hashes:
  verify=root/geo/'surface.verify'
  lines=verify.read_text(encoding='utf-8').splitlines()if verify.is_file()else[]
  if len(lines)<3 or lines[2].strip()!='rain-surface-v2':mismatches.append('invalid/missing surface.verify')
  else:
   for name,sha in((model,lines[0].strip()),(mask,lines[1].strip())):
    f=root/name
    if f.is_file():
     if digest(f)!=sha:mismatches.append(name)
     else:verified+=1
 report=dict(root=str(root),criticalFilesChecked=len(set(required)),missingOrEmpty=missing,hashesRequested=args.check_hashes,hashesVerified=verified,hashMismatches=mismatches,
  passed=not missing and not mismatches,
  limits='Runtime Lua set and verified assets only; not shaders, textures in general, CSP execution or a visual/FPS test.')
 print(json.dumps(report,ensure_ascii=False,indent=2));return 0 if report['passed']else 1
if __name__=='__main__':sys.exit(main())
