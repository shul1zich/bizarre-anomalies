"""Extract the exact relevant GLua methods from a local Z-City checkout.
Usage: python tests/zc_native_fixture.py /path/to/Z-City-main /tmp/zc_fixture.lua
Run from addon directory: BZ_ZCITY_FIXTURE=/tmp/zc_fixture.lua texlua tests/wou.lua
This is a targeted API-contract regression, NOT a full GMod execution.
"""
from pathlib import Path
import re, sys
z=Path(sys.argv[1])/'lua'
base=(z/'weapons/homigrad_base/shared.lua').read_text(encoding='utf-8-sig')
ammo=(z/'entities/ammo_base/init.lua').read_text(encoding='utf-8-sig')
def extract(src,name):
    # These inspected methods have unindented top-level end and no multiline comments.
    m=re.search(r'^function '+re.escape(name)+r'\([^\n]*\)\n.*?^end\s*$',src,re.M|re.S)
    if not m: raise SystemExit('Source contract missing: '+name)
    return m.group(0)
def glua(s):
    s=re.sub(r'//[^\n]*','',s)
    s=s.replace('!=','~=').replace('!','not ')
    return s
chunks=[glua(extract(base,'SWEP:'+n)) for n in ('Shoot','PrimaryAttack','PrimaryShoot','Draw')]
bullet=(z/'weapons/homigrad_base/sh_bullet.lua').read_text(encoding='utf-8-sig')
trace=glua(extract(bullet,'SWEP:GetTrace')).replace('function SWEP:GetTrace(', 'function BZNativeTrace(self,')
chunks.append('local tr = {}\nlocal util_TraceLine = util.TraceLine\n'+trace)
chunks.append(glua(extract(ammo,'ENT:Use')).replace('function ENT:Use(activator)','function BZNativeAmmoUse(self,activator)'))
gren=(z/'weapons/weapon_hg_grenade_tpik.lua').read_text(encoding='utf-8-sig')
tom=(z/'weapons/weapon_tomahawk.lua').read_text(encoding='utf-8-sig')
chunks.append(glua(extract(gren,'SWEP:Throw')).replace('function SWEP:Throw(mul, time, nosound, throwPosAdjust, throwAngAdjust)', 'function BZNativeGrenadeThrow(self,mul,time,nosound,throwPosAdjust,throwAngAdjust)'))
chunks.append(glua(extract(tom,'SWEP:CustomAttack2')).replace('function SWEP:CustomAttack2()', 'function BZNativeTomahawkThrow(self)'))
revolver=(z/'weapons/weapon_revolver2.lua').read_text(encoding='utf-8-sig')
chunks.append(glua(extract(revolver,'SWEP:Shoot')).replace('function SWEP:Shoot(override)','function BZNativeDrumShot(self,override)'))
chunks.append(glua(extract(revolver,'SWEP:ShiftDrum')).replace('function SWEP:ShiftDrum(val)','function BZNativeShift(self,val)'))
drop=(z/'weapons/homigrad_base/sv_drop.lua').read_text(encoding='utf-8-sig')
source=drop.replace('local function drop(', 'function drop(')
chunks.append(drop[drop.index('local vpang'):drop.index('local function drop')]+glua(extract(source,'drop')).replace('function drop(', 'function BZNativeDrop('))
physiology=(z/'homigrad/organism/tier_1/sv_input.lua').read_text(encoding='utf-8-sig')
wound=glua(extract(physiology,'hg.organism.AddWound')).replace('function hg.organism.AddWound(', 'function BZNativeAddWound(')
# continue on the last iteration is equivalent to break in plain Lua.
chunks.append(wound.replace('if i == 2 and not outputHole[1] then continue end','if i == 2 and not outputHole[1] then break end'))
Path(sys.argv[2]).write_text('\n\n'.join(chunks)+'\n',encoding='utf-8')
