"""Rebuild the reference table with the *shipped* classifier. No external Lua is run.
python3 tools/inverse_catalog.py Z-City/lua/weapons WFA/lua/weapons [--check]
"""
from collections import Counter
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
addon = root / 'bizarre_anomalies'
pattern = re.compile(r"""^\s*SWEP\.([.\w]+)\s*=\s*(?:"((?:\\.|[^"\\])*)"|'((?:\\.|[^'\\])*)'|([\w.+-]+))""", re.M)


def scan(folder):
    for p in sorted(folder.glob('weapon_*')):
        files = [p / name for name in ('shared.lua', 'init.lua', 'cl_init.lua')] if p.is_dir() else [p]
        values = {}
        for file in files:
            if not file.is_file() or file.suffix != '.lua':
                continue
            code = re.sub(r'--\[\[.*?\]\]', '', file.read_text(errors='replace'), flags=re.S)
            for key, double, single, atom in pattern.findall(code):
                if file.name == 'cl_init.lua' and key != 'PrintName':
                    continue
                values[key] = (double or single or atom).replace(r'\"', '"').replace(r"\'", "'")
        if values:
            yield p.name if p.is_dir() else p.stem, values


def quote(value):
    return json.dumps(value, ensure_ascii=False)


def value(v):
    if v in ('true', 'false') or re.fullmatch(r'[+-]?\d*\.?\d+', v):
        return v
    return quote(v)


def row(name, d):
    fields = ('Base', 'ENT', 'HoldType', 'NumBullet', 'DamagePrimary', 'DamageSecondary',
              'Penetration', 'PenetrationPrimary', 'TwoHanded', 'ismelee2')
    attrs = [f'{k}={value(d[k])}' for k in fields if k in d]
    primary = [f'{k}={value(d["Primary."+k])}' for k in ('Ammo', 'Damage', 'Automatic', 'Wait')
               if 'Primary.' + k in d]
    return 'run(' + quote(name) + ',{' + ','.join(attrs) + ',Primary={' + ','.join(primary) + '}})'


def main():
    sources = [('Z-City', Path(sys.argv[1])), ('WFA', Path(sys.argv[2])), ('BZR', addon/'lua/weapons')]
    entries = [(src, c, d) for src, folder in sources for c, d in scan(folder)]
    if len(set(src for src, _, _ in entries)) != len(sources):
        raise ValueError('Empty weapon tree')
    defs = {c: d for _, c, d in entries}
    script = ["""CLIENT=false; BZ={}
function IsValid(w) return w~=nil end
dofile('lua/bizarre/inverse/sh_rules.lua')
dofile('lua/bizarre/inverse/sv_classes.lua')
local function run(name,w)
    w.GetClass=function() return name end
    local n=BZ.Inverse.Weapon(w)
    print(n)
end"""]
    items = []
    for src, c, fields in entries:
        d = fields.copy()
        base = d.get('Base')
        for _ in range(10):
            if base not in defs or base == 'weapon_base':
                break
            d = {**defs[base], **d}
            base = defs[base].get('Base')
        script.append(row(c, d).replace('{,Primary', '{Primary'))
        items.append((src, c, d))
    with tempfile.TemporaryDirectory(dir=root) as temp:
        lua = Path(temp) / 'catalog.lua'
        lua.write_text('\n'.join(script))
        result = subprocess.run(['texlua', lua], cwd=addon, text=True, stdout=subprocess.PIPE)
        if result.returncode:
            raise ValueError(result.stdout[-450:])
        labels = result.stdout.splitlines()
    assert len(labels) == len(items)
    names = ['Utility / base', 'Fists', 'Light melee', 'Heavy melee', 'Light firearms',
             'Medium firearms', 'Heavy firearms', 'Shotguns', 'Explosives']
    groups = [[] for _ in names]
    for (src, c, d), label in zip(items, labels):
        def get(k):
            return d.get(k, '—').replace('|', '/').strip()
        ammo = get('Primary.Ammo')
        if ammo in ('—', 'none'):
            ammo = get('ENT') if 'ENT' in d else get('DamageType')
        power = get('DamagePrimary') if 'DamagePrimary' in d else get('Primary.Damage')
        pen = get('PenetrationPrimary') if 'PenetrationPrimary' in d else get('Penetration')
        groups[int(label)].append(f"| {src} | `{c}` | {get('PrintName')} | {ammo} | {power} | {pen} | {get('Primary.Wait')} |")
    lines = ['# INVERSE · Weapon reference / Классификация оружия', '',
             'The table uses default SWEP declarations. Runtime damage type and real ammunition take priority. '
             'Category 00 lists controls, base classes and non-combat items.', '',
             'Таблица построена по объявлениям SWEP и их базовым классам. Числа отражают поля исходников до расчёта брони и травм. '
             'Для нестандартных режимов важны фактическая атака и патрон. Прочерк означает отсутствие явного значения.', '',
             ' · '.join(f'{k} **{v}**' for k, v in Counter(src for src, _, _ in items).items()), '',
             'SCHULTZ I .357 — 05 · SIX IN ONE B32 — 06 · SCHULTZ II REQUIEM 12.7×55 — 06 · Metal Debris — 08.', '']
    for idx in [*range(1, 9), 0]:
        lines += [f'## {idx:02} · {names[idx]} ({len(groups[idx])})', '',
                  '| Source | Class | Name | Ammo / impact | Damage | Penetration | Wait |',
                  '|---|---|---|---|---|---|---|', *groups[idx], '']
    text = '\n'.join(lines)
    path = root / 'INVERSE_WEAPONS.md'
    if '--check' in sys.argv:
        assert path.read_text() == text, 'Regenerate INVERSE_WEAPONS.md'
    else:
        path.write_text(text)
    print(f'{len(items)} SWEPs', Counter(labels))


if __name__ == '__main__':
    main()
