"""Extract the exact relevant GLua methods from a local Z-City checkout.
Usage: python tests/zc_native_fixture.py /path/to/Z-City-main /tmp/zc_fixture.lua [path/to/weapon_ptrs.lua [path/to/weapon_revolverequiem.lua]]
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
classes=(z/'homigrad/playerclass/sh_tier_0.lua').read_text(encoding='utf-8-sig')
chunks.append('BZPlayerMeta={}\ndo local PlayerMeta=BZPlayerMeta\nlocal classList=player and player.classList or {}\nBZClasses=classList\nlocal meta\n'+
              extract(classes,'PlayerMeta:GetPlayerClass')+'\n'+extract(re.sub(r'\) *--[^\n]*',')',classes),'PlayerMeta:PlayerClassEvent')+'\nend')
server_classes=(z/'homigrad/playerclass/sv_tier_0.lua').read_text(encoding='utf-8-sig')
chunks.append('do local Player=BZPlayerMeta local classList=BZClasses\n'+extract(server_classes,'Player:SetPlayerClass')+'\nend')
# Replay the synchronous native spawn window with a test Player:Spawn
# dispatching our hook. The remainder of FakeUp restores the old loadout.
fake=(z/'homigrad/fake/sv_tier_0.lua').read_text(encoding='utf-8-sig')
up=extract(fake,'hg.FakeUp')
window=up[up.index('OverrideSpawn = true'):up.index('ply:Spawn()')+len('ply:Spawn()')]
assert 'hg.OverrideSpawn(ply)' in window and 'OverrideSpawn = nil' in up[up.index('ply:Spawn()'):]
chunks.append('function BZNativeFakeSpawn(ply)\nlocal hg={}\n'+extract(fake,'hg.OverrideSpawn')+'\n'+glua(window)+'\nOverrideSpawn = nil\nend')
# Reincarnation is NOT FakeUp. Exercise the native split between Getup and
# Spawn, including the actual slot initializer that normally runs at Spawn.
utility=(z/'homigrad/sh_utility.lua').read_text(encoding='utf-8-sig')
client=(z/'homigrad/fake/cl_fake.lua').read_text(encoding='utf-8-sig')
inventory=(z/'weapons/homigrad_base/sh_weaponsInv.lua').read_text(encoding='utf-8-sig')
org0=(z/'homigrad/organism/tier_0/sv_tier_0.lua').read_text(encoding='utf-8-sig')
org1=(z/'homigrad/organism/tier_1/sv_organism.lua').read_text(encoding='utf-8-sig')

def callback(src, signature):
    start=src.index(signature)
    pad=src[src.rfind('\n',0,start)+1:start]
    assert not pad.strip()
    end=src.index('\n'+pad+'end)',start)
    return glua(src[src.index('function(',start):end])+'\nend'

branch=utility[utility.index('hook.Run("Player Getup", ply)'):utility.index('hook.Run("Player Spawn", ply)')+len('hook.Run("Player Spawn", ply)')]
chunks.append("""function BZLifeFixture(lply)
local noop=function() end
local weaponInv={Sync=noop}
local hook={Run=noop}
local hg={override={},organism={list={}},send_organism=function(o) assert(o.owner.fullsend) end}
local module=setmetatable({},{__index=function() return {noop} end})
local fakeTimer,follow
local clear="""+callback(org1,'hook.Add("Org Clear", "Main"')+"""
local hook_Run=function(k,o) assert(k=='Org Clear'); clear(o) end
"""+glua(extract(org0,'hg.organism.Add'))+'\n'+glua(extract(org0,'hg.organism.Clear'))+"""
local getup="""+callback(client,'hook.Add("Player Getup", "Fake"')+"""
local spawn="""+callback(client,'hook.Add("Player Spawn", "fuckingremoveragdoll"')+"""
local CLIENT,SERVER,eightbit=true,false,nil
local function dispatch(ply)
"""+glua(branch)+"""
    end
end
local function run(override)
    local calls={}
    hg.override[lply]=override
    fakeTimer=CurTime()+30
    follow=true
    hook.Run=function(name,p)
        calls[#calls+1]=name
        if name=='Player Getup' then getup(p) else spawn(p) end
    end
    dispatch(lply)
    hook.Run=noop
    return table.concat(calls,'/'),fakeTimer,follow
end
"""+inventory[inventory.index('function weaponInv.CreateLimit('):inventory.index('function weaponInv.CreateLimitAmmo(')]+"""
local slots="""+callback(inventory,'hook.Add("Player Spawn", "homigrad-weapons-inv2"')+"""
return run,slots,hg.organism
end""")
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
pain=(z/'homigrad/organism/tier_1/modules/sv_pain.lua').read_text(encoding='utf-8-sig')
chunks.append('local min,max=math.min,math.max\n'+glua(extract(pain,'hg.organism.paincheck')).replace('function hg.organism.paincheck(', 'function BZNativePainCheck('))
wound=glua(extract(physiology,'hg.organism.AddWound')).replace('function hg.organism.AddWound(', 'function BZNativeAddWound(')
# continue on the last iteration is equivalent to break in plain Lua.
chunks.append(wound.replace('if i == 2 and not outputHole[1] then continue end','if i == 2 and not outputHole[1] then break end'))
# SCHULTZ contracts. The native plugin supplies translation, Think and Die.
# Only external plugin hooks/network transport are injected by the harness.
import textwrap
phys=textwrap.dedent((z/'homigrad/phys_bullets/sh_plugin.lua').read_text(encoding='utf-8-sig'))
def plugin_function(name):
    m=re.search(r'^\t(?:local )?function '+re.escape(name)+r'\([^\n]*\)\n.*?^\tend\s*$',phys,re.M|re.S)
    if not m: raise SystemExit('Missing PhysBullet method '+name)
    return glua(m.group(0))
plugin=['function BZNativePhysics(PLUGIN)']
for method in ('define_if_not_defined','translate_default_bullet_to_phys','copy_bullet',
               'PLUGIN.CalcHit','PLUGIN.CalcMaterialResist','PLUGIN.CalcVelocityLostInMaterial',
               'PLUGIN.Class_Bullet:Hit','PLUGIN.Class_Bullet:Think','PLUGIN.Class_Bullet:SetVelocity',
               'PLUGIN.Class_Bullet:Die','PLUGIN.Class_Bullet:Remove','PLUGIN.CreateBullet'):
    plugin.append(plugin_function(method))
chunks.append('\n'.join(plugin+['end']))
reload=(z/'weapons/homigrad_base/sh_reload.lua').read_text(encoding='utf-8-sig')
svreload=(z/'weapons/homigrad_base/sv_reload.lua').read_text(encoding='utf-8-sig')
grenade=(z/'entities/ent_hg_grenade/init.lua').read_text(encoding='utf-8-sig')
svdeploy=(z/'weapons/homigrad_base/sv_holster_deploy.lua').read_text(encoding='utf-8-sig')
shdeploy=(z/'weapons/homigrad_base/sh_holster_deploy.lua').read_text(encoding='utf-8-sig')
chunks.append(glua(extract(shdeploy,'SWEP:Deploy')).replace('function SWEP:Deploy()', 'function BZClientDeploy(self)'))
for src,name in ((svdeploy,'SWEP:Deploy'),(svdeploy,'SWEP:Deploy_End'),
                 (shdeploy,'SWEP:Step_HolsterDeploy'),(base,'SWEP:CanUse'),
                 (reload,'SWEP:CanReload'),(reload,'SWEP:ReloadEnd'),(svreload,'SWEP:Reload'),(grenade,'ENT:Arm')):
    method=name.split(':')[1]
    chunks.append(glua(extract(src,name)).replace('function '+name+'(', 'function BZNative'+method+'(self,').replace('(self,)', '(self)'))
revolver357=(z/'weapons/weapon_revolver357.lua').read_text(encoding='utf-8-sig')
revolver2=(z/'weapons/weapon_revolver2.lua').read_text(encoding='utf-8-sig')
spray=(z/'weapons/homigrad_base/sh_spray.lua').read_text(encoding='utf-8-sig')
worldmodel=(z/'weapons/homigrad_base/sh_worldmodel.lua').read_text(encoding='utf-8-sig')
assert 'SWEP.Base = "weapon_revolver2"' in revolver357 and 'SWEP.Base = "homigrad_base"' in revolver2
assert 'SWEP.Ergonomics = 0.9' in revolver357 and 'SWEP.CooldownDeploy' not in revolver357+revolver2
assert re.search(r'^SWEP\.CooldownDeploy\s*=\s*1\s*$',shdeploy,re.M)
assert 'self.deploy and (self.CooldownDeploy / self.Ergonomics)' in worldmodel
assert 'self.RecoilMul' in spray and 'self.addSprayMul' in spray
ammos=(z/'homigrad/sh_ammostuff.lua').read_text(encoding='utf-8-sig')
b32=ammos.split('name = "14.5x114mm B32"',1)[1].split('BulletSettings = {',1)[1].split('}',1)[0]
fields=['Damage','Force','Speed','Penetration','Diameter','Mass']
chunks.append('BZNativeB32={'+','.join(k+'='+re.search(r'\b'+k+r'\s*=\s*([0-9.]+)',b32)[1] for k in fields)+'}')
assert 'SWEP.Primary.Ammo = ".357 Magnum"' in revolver357
assert re.search(r'\["\.357magnum"\]\s*=\s*\{\s*name = "\.357 Magnum"',ammos)
assert 'scripted_ents.Register(ammoent, "ent_ammo_" .. name)' in ammos

# Only the server implementations. Native Heal often returns nil even
# after spending a dose. Blood bags implement transfer in Think instead.
chunks.append('local hg_healanims={GetBool=function() return false end}')
for item,method,key in (('bandage_sh','Bandage','Bandage'),('bandage_sh','Heal','Wrap'),
                        ('tourniquet','Heal','Tourniquet'),('medkit_sh','Heal','Medkit'),
                        ('painkillers','Heal','Pills'),('morphine','Heal','Injection'),
                        ('bloodbag','Think','Transfusion')):
    source=(z/('weapons/weapon_'+item+'.lua')).read_text(encoding='utf-8-sig')
    m=re.search(r'^(\t?)function SWEP:'+method+r'\([^\n]*?\).*?^\1end[ \t]*$',source,re.M|re.S)
    if not m: raise SystemExit('Missing treatment method '+item)
    code=glua(re.sub(r'/\*.*?\*/','',m.group(0),flags=re.S)).replace('function SWEP:'+method+'(', 'function BZNative'+key+'(self,')
    chunks.append(code.replace('(self,)', '(self)'))
fake=(z/'weapons/homigrad_base/sv_fake.lua').read_text(encoding='utf-8-sig')
chunks.append(glua(extract(fake,'SWEP:RemoveFake')).replace('function SWEP:RemoveFake()', 'function BZNativeRemoveFake(self)'))
# The optional global replacement is a native EntityFireBullets hook.
replacement=phys.split('hook.Add("EntityFireBullets", "あPhysBullets", ',1)[1].split('\nend)',1)[0]
chunks.append('function BZInstallReplacement(PLUGIN) BZReplacePhysical='+glua(replacement)+'\nend end')
# Execute the actual server shot, trace/dispatch and delayed callback chain.
# Keep the lexical bulletHit upvalue shared exactly as in sh_bullet.lua.
luabullets=(z/'homigrad/sh_luabullets.lua').read_text(encoding='utf-8-sig')
def rifle(source):
    assert 'SWEP.Base = "homigrad_base"' in source
    assert not re.search(r'function SWEP:(?:FireBullet|FireLuaBullets|PostFireBullet)\(',source)
    assert 'UsePhysBullets' not in source
    fields=[]
    for key in ('Ammo','Force','Damage','Spread'):
        val=re.search(r'^SWEP\.Primary\.'+key+r'\s*=\s*([^\s]+(?: B32")?)',source,re.M)[1]
        fields.append(key+'='+val)
    assert 'Ammo="14.5x114mm B32"' in fields
    assert re.search(r'^SWEP\.NumBullet\s*=\s*1\s*$',source,re.M)
    return '{NumBullet=1,Primary={'+','.join(fields)+'}}'
chunks.append('BZPtrd='+rifle((z/'weapons/weapon_ptrd.lua').read_text(encoding='utf-8-sig')))
if len(sys.argv)>3:
    chunks.append('BZPtrs='+rifle(Path(sys.argv[3]).read_text(encoding='utf-8-sig')))
chunks.append('function BZNativeDispatch(SWEP,ENTITY,visual)\nlocal Splash,Impact,Tracer=visual,visual,visual\n'
              'local numbullets,MAX_TRACE_LENGTH=0,math.sqrt(3)*32768\n'
              'local ai_debug_shoot_positions,sv_showpenetration,sv_showplayerhitboxes,sv_showimpacts,phys_pushscale='
              'GetConVar(),GetConVar(),GetConVar(),GetConVar(),GetConVar()\n'
              +glua(luabullets[luabullets.index('local function Damage('):luabullets.index('local function Tracer(')])
              +glua(extract(luabullets,'ENTITY:FireLuaBullets'))
              +'\nlocal hg_bulletholes=GetConVar()\nlocal shootDecalRand=5\n'
              +glua(bullet[bullet.index('local surface_hardness'):bullet.index('if SERVER then')])
              +'\nlocal bulletHit\n'
              +glua(bullet[bullet.index('local function callbackBullet('):bullet.index('function SWEP:CallbackBullet(')])
              +glua(bullet[bullet.index('local allowedMats'):bullet.index('hg.callbackBullet = callbackBullet')])
              +'\nhg.bulletHit=bulletHit\n'
              +glua(extract(bullet,'SWEP:FireBullet'))+'\n'+glua(extract(bullet,'SWEP:PostFireBullet'))+'\nend')

if len(sys.argv)>4:
    requiem=Path(sys.argv[4]).read_text(encoding="utf-8-sig")
    for marker in ('SWEP.Base = "homigrad_base"', 'SWEP.Primary.ClipSize = 5', 'SWEP.Primary.Ammo = "12.7x55 mm"'):
        assert marker in requiem
    chunks.append('BZRequiem={}\ndo local SWEP=BZRequiem')
    for name in ('Shoot','ShiftDrum','GetDrum','InitializePost','RevolverPostInit','InsertAmmo'):
        chunks.append(glua(extract(requiem,'SWEP:'+name)))
    chunks.append(glua(extract(requiem.replace('\n\tfunction SWEP:SendDrum()', '\nfunction SWEP:SendDrum()')
                              .replace('self:SetNWString("drum",stringythingy)\n\tend','self:SetNWString("drum",stringythingy)\nend'),
                              'SWEP:SendDrum')))
    chunks.append('end')
    charge=ammos.split('name = "12.7x55 mm"',1)[1].split('BulletSettings = {',1)[1].split('}',1)[0]
    chunks.append('BZRequiemAmmo={'+','.join(k+'='+re.search(r'\b'+k+r'\s*=\s*([0-9.]+)',charge)[1]
                  for k in ('Damage','Force','Speed','Penetration','Diameter'))+'}')

Path(sys.argv[2]).write_text('\n\n'.join(chunks)+'\n',encoding='utf-8')
