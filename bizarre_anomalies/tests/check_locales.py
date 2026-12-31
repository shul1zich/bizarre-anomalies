"""Audit BZR Lua sources without loading Garry's Mod. No external dependencies."""
import collections
import pathlib
import re
import sys

lua = pathlib.Path(__file__).resolve().parents[1] / 'lua'
locale = lua / 'bizarre/locale'
errors = []
def check(ok, where, msg):
    if not ok:
        errors.append(f'{where}: {msg}')

def keys(code):
    text = (locale / (code+'.lua')).read_text(encoding='utf-8')
    guide = (locale / ('guide_'+code+'.lua')).read_text(encoding='utf-8')
    check('—' not in guide, code, 'long dash in guide text')
    text += guide
    counts = collections.Counter(re.findall(r"^\s*\['([\w.]+)'\]\s*=", text, re.M))
    for k, n in counts.items():
        check(n == 1, code, f'duplicate key {k}')
    if code == 'en':
        check(not re.search('[а-яА-ЯёЁ]', text), code, 'Cyrillic text in English dictionary')
    else:
        # The Lua test also exercises this include and its actual prompt count.
        counts.update(f'typing.{i}' for i in range(1,21))
    return set(counts)

en, ru = keys('en'), keys('ru')
check(en and en == ru, 'parity', sorted(en ^ ru))
groups = {k.partition('.')[0] for k in en}
# Check indirect references as well as direct BZ.L calls. Configuration keys,
# sound paths and engine identifiers have separate namespaces.
literal = re.compile(r"""['"]([a-zA-Z]+\.[a-zA-Z0-9_]+)['"]""")
direct = re.compile(r"""BZ\.(?:L\(\s*|(?:Notify|Console)\([^,]+,\s*|BindText\(.*?,\s*['"]Set\w+['"],\s*)['"]([\w.]+)['"]""")
exceptions = {
    'bizarre/revenant/sv_oosd.lua': 'Трек остановлен.', # existing external callback
    'bizarre/revenant/sv_life.lua': 'ШУЛЬЦ', # Z-City persona, not BZR copy
}
refs = set()
def require(key, where):
    refs.add(key)
    check(key in en, where, 'missing '+key)

files = 0
for path in sorted(lua.rglob('*.lua')):
    if path.parent == locale:
        continue
    files += 1
    name = path.relative_to(lua).as_posix()
    for no, line in enumerate(path.read_text(encoding='utf-8').splitlines(),1):
        where = f'{name}:{no}'
        if line.lstrip().startswith('--'):
            continue
        if name in exceptions:
            line = line.replace(exceptions[name],'')
        check(not re.search('[а-яА-ЯёЁ]', line), where, 'untranslated text outside dictionaries')
        check('gmod_language' not in line, where, 'language access outside locale module')
        check(not re.search(r':ChatPrint\s*\(', line), where, 'use BZ.Notify for player messages')
        for k in literal.findall(line):
            if k.partition('.')[0] in groups:
                require(k, where)
        for k in direct.findall(line):
            if not k.endswith('.'):
                require(k, where)
        if name.startswith('bizarre/paradox/cl_'):
            for field in re.findall(r'\blang\.(\w+)', line):
                require('pp.'+field, where)
        if name == 'bizarre/timestop/cl_clock.lua':
            for field in re.findall(r'\btxt\.(\w+)', line):
                require('clock.'+field, where)
        for ability in re.findall(r"BZ\.RegisterAnomaly\('([\w_]+)'", line):
            require('help.'+ability, where)
for path in (lua/'weapons').glob('weapon_bz_*/shared.lua'):
    require('weapon.'+path.parent.name[10:], path.name)
for prefix, count in [('pp.order',6),('pp.help',6),('pp.mode',3),('pp.hint',3),('typing.',20),('trialName.',14),('instruction.',14)]:
    for i in range(1,count+1):
        require(prefix+str(i), prefix)
for lang in ('en','ru'):
    require('menu.'+lang, 'language picker')
for script in ('sv_paradox.lua','paradox/sv_orders.lua','paradox/sv_hunt.lua'):
    for result in re.findall(r"return (?:true|false),[^\n]*?'([a-zA-Z]+)'", (lua/'bizarre'/script).read_text()):
        require('pp.'+result, script)
for result in ('loaded','pin','noGrenade','fragGiven','flashGiven'):
    require('pp.'+result, 'grenade transfer')
reasons = (lua/'bizarre/sv_schultz.lua').read_text()
for script in (lua/'bizarre/schultz').glob('sv_*.lua'):
    for reason in re.findall(r"S.Reject\(s,'([^']+)'", script.read_text()):
        check("['"+reason+"']=" in reasons or reason+"='schultz." in reasons, script.name, reason)
if errors:
    sys.exit('\n'.join(errors))
print(f'BZR source audit OK: {files} Lua files, {len(en)} EN/RU keys, {len(refs)} checked references')
