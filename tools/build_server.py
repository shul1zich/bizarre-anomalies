"""Reproduce the FORM I server package without shipping the REVENANT preview.
Run from a git checkout that contains the pinned release base."""
import io
import re
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASE = '59a16f7ef515ac0951fe6371865acfe5f0d2edfb'
ADDON = 'bizarre_anomalies/'
DEV = re.compile(rb'revenant|schultz_ii|bz_rev_|SCHULTZ II|BZ\.Suppressed|BZ\.R\.', re.I)


def project(path, data):
    # Only the reviewed FORM I hotfix files may overlay the pinned build.
    if path in ('lua/bizarre/schultz/cl_response.lua', 'lua/bizarre/sv_schultz.lua'):
        data = (ROOT / ADDON / path).read_bytes()
    if not path.endswith('.lua'):
        return data
    if path in ('lua/autorun/bz_init.lua', 'lua/bizarre/sv_admin.lua'):
        data = b''.join(line for line in data.splitlines(True) if b'revenant' not in line.lower())
    for clause in (
        b" or id=='schultz_ii'",
        b" or w:GetClass()=='weapon_bz_schultz_ii'",
        b' or BZ.Revenant and BZ.Revenant.owners[p]',
        b' or BZ.Revenant and next(BZ.Revenant.owners)',
        b' or BZ.Revenant and BZ.Revenant.Personal(p,w)',
        b'    if BZ.Suppressed and BZ.Suppressed(s.p) then return false end\n',
        b' and not (BZ.Suppressed and BZ.Suppressed(p))',
    ):
        data = data.replace(clause, b'')
    if DEV.search(data):
        raise SystemExit('Unexpected FORM II dependency in ' + path)
    return data


def build(dest):
    archive = subprocess.check_output(['git', 'archive', '--format=zip', BASE, ADDON], cwd=ROOT)
    files = {}
    with zipfile.ZipFile(io.BytesIO(archive)) as base:
        for name in base.namelist():
            path = name[len(ADDON):]
            if path != 'addon.json' and not path.startswith(('lua/', 'sound/', 'materials/')):
                continue
            if name.endswith('/') or DEV.search(path.encode()):
                continue
            files[name] = project(path, base.read(name))
    for name, data in files.items():
        if not name.endswith('.lua'):
            continue
        for match in re.findall(rb"""(?:include|AddCSLuaFile)\(\s*['"]([^'"]+\.lua)['"]\s*\)""", data):
            dep = match.decode()
            if ADDON + 'lua/' + dep not in files and str(Path(name).parent / dep) not in files:
                raise SystemExit('Missing dependency in ' + name + ' -> ' + dep)
    with zipfile.ZipFile(dest, 'w') as package:
        for name in sorted(files):
            package.writestr(zipfile.ZipInfo(name), files[name], compress_type=zipfile.ZIP_DEFLATED)
    with zipfile.ZipFile(dest) as result:
        if result.testzip():
            raise SystemExit('ZIP integrity failure')
    print('Server ZIP verified, base', BASE, 'files', len(files), 'Lua', sum(n.endswith('.lua') for n in files))


if __name__ == '__main__':
    build(sys.argv[1])
