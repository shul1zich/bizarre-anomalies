"""Extract selected Compound V methods from a mounted addon without redistributing it."""
from pathlib import Path
import re
import sys

root = Path(sys.argv[1]) / 'lua/autorun'
src = (root / 'server/sv_supe_organism.lua').read_text(encoding='utf-8-sig')
cfg = (root / 'sh_supe_config.lua').read_text(encoding='utf-8-sig')


def region(start, end):
    return src[src.index(start):src.index(end, src.index(start))]


parts = ['local CT,max=CurTime,math.max', 'local TB=THEBOYS',
         re.search(r'^THEBOYS.NW = \{.*?^\}', cfg, re.M | re.S).group(),
         'local NW,A=TB.NW,TB.Abilities',
         region('local function T(p)', 'local function fake('),
         region('local function ampCount(', 'function TB.Grant('),
         region('function TB.StopStates(', 'function TB.Guard('),
         region('function TB.Wipe(', 'function TB.PowerMul('),
         next(line for line in src.splitlines() if line.startswith('function TB.BurnSerum(')),
         region('hook.Add("PostPostPlayerDeath", "TB_KimikoRevive"', 'hook.Add("PlayerFootstep", "TB_Noir"')]
damage=(root / 'server/sv_supe_damage.lua').read_text(encoding='utf-8-sig')
parts.append(damage[damage.index('local function wrap()'):damage.index('hook.Add("InitPostEntity", "TB_WrapDamage"')]+'\nTB.TestWrap=wrap')
Path(sys.argv[2]).write_text('\n'.join(parts), encoding='utf-8')
