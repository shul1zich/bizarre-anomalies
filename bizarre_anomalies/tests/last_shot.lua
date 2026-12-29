-- Run with BZ_ZCITY_FULL_ROOT=<Z-City checkout> BZ_WFA_ROOT=<WFA lua directory>.
-- Use the mounted sources directly. The engine, audio mixer and bullet impacts
-- are counters, not a GMod client or a second implementation of Shoot.
local z,wfa=os.getenv('BZ_ZCITY_FULL_ROOT'),os.getenv('BZ_WFA_ROOT')
if not z or not wfa then print('SKIP native last shot (set BZ_ZCITY_FULL_ROOT and BZ_WFA_ROOT)');return end
local function read(path)
    local f=assert(io.open(path));local s=f:read('*a');f:close()
    return s:gsub('\r','')
end
local function run(src)
    src=src:gsub('//[^\n]*',''):gsub('!=','~='):gsub('!','not ')
    assert((loadstring or load)(src))()
end
local function method(s,k)
    run(assert(s:match('function SWEP:'..k..'%([^\n]*.-\nend'),'missing '..k))
end
local function noop() end
local function yes() return true end
local function no() return false end
local checks,now,cmd,first=0,120,75,true
local function check(x,n) checks=checks+1;assert(x,n) end
function CurTime() return now end
function IsFirstTimePredicted() return first end
function IsValid(x) return type(x)=='table' end
function Angle(...) return {...} end
function Vector() return {Mul=noop} end
function GetGlobalBool() return false end
function DynamicLight() return {} end
function AddCSLuaFile() end
math.Round=function(x) return math.floor(x+.5) end
math.Clamp=function(x,l,h) return math.max(l,math.min(x,h)) end
string.Replace=string.gsub
function string.Split(s)
    local t={};for v in s:gmatch('%S+') do t[#t+1]=v end;return t
end
table.Copy=function(t) local v={};for k,x in pairs(t) do v[k]=x end;return v end
local function realm(client) CLIENT=client;SERVER=not client end
local p={organism={},Alive=yes,IsPlayer=yes,IsNPC=no,EyePos=Vector,
    GetCurrentCommand=function() return {CommandNumber=function() return cmd end} end}
local lp=p
function LocalPlayer() return lp end
function GetViewEntity() return p end
local callbacks,packet,fields={}
local function write(x) packet[#packet+1]=x end
local function pop() return table.remove(fields,1) end
net={Receive=function(k,f) callbacks[k]=f end,Start=function(k,lossy) packet={k,lossy=lossy} end,
    WriteUInt=write,WriteBool=write,WriteEntity=write,Broadcast=noop,
    ReadEntity=pop,ReadUInt=pop,ReadBool=pop}
local function deliver(msg,w)
    fields={w,msg[3],msg[4]}
    callbacks[msg[1]]()
end
util={PrecacheSound=noop,QuickTrace=function() return {} end}
concommand={GetTable=function() return {} end}
hook={Add=noop}
game={SinglePlayer=no}
hg={ammotypeshuy={ammo={BulletSettings={}}},GetCurrentCharacter=noop,ConVars={}}
file={Exists=yes}
hg_gunshotvolume={GetFloat=function() return 1 end}
hg_highpitchgunfire={GetBool=no};hg_gopro=hg_highpitchgunfire
local base={CanUse=yes}
local native={homigrad_base=base}
weapons={GetStored=function(k) return native[k] end,Get=function() return {Primary={Automatic=false}} end}
z=z..'/lua/weapons/'
realm(true);SWEP=base
local src=read(z..'homigrad_base/shared.lua')
for _,name in ipairs({'CanPrimaryAttack','PrimaryAttack','PrimaryShoot','PrimaryShootPost','Draw','PrimaryShootEmpty','EmitShoot'}) do
    method(src,name)
end
local rep=read(z..'homigrad_base/sh_replicate.lua')
run(rep:sub(1,assert(rep:find('function SWEP:KeyDown',1,true))-1))
BZ={Suppressed=no,Body=function(o) return o.FakeRagdoll or o end}
dofile('lua/bizarre/sh_schultz.lua')
local S=BZ.Schultz
local R={C={class='weapon_bz_schultz_ii',base='weapon_revolverequiem'},owners={},cue={}}
BZ.Revenant=R
S.owners={};S.Control=yes
dofile('lua/bizarre/schultz/cl_response.lua')
dofile('lua/bizarre/schultz/sv_inventory.lua')
local hud
local function sync(s) hud=table.Copy(S.Snapshot(s,s.capacity)) end
S.Sync=sync;R.Sync=sync;S.Reconcile=noop;R.Align=noop;R.Personal=yes
R.Commit=function(s) S.CommitDrum(s.gun);sync(s) end
local function gun(class,def)
    local u=setmetatable({class=class,ammo=0,Primary={Next=0,Wait=.24,SoundFP='near',Force=70,Ammo='ammo'},
        nw={},shot2=0,AutomaticDraw=true,ShootAnimMul=2,PPSMuzzleEffect='muzzle',Drum={},
        rounds=0,reports=0,spent=0,recoil=0,flashes=0,shells=0,HasAttachment=no,IsPistolHoldType=yes,
        CanPrimaryAttack=base.CanPrimaryAttack,GetOwner=function() return p end,KeyDown=no,
        SendDrum=noop,SetLastShootTime=noop,PlaySndDist=noop,GetNWBool=no,ShouldUseFakeModel=no,
        GetWeaponEntity=function(self) return self end,GetMuzzleAtt=function() return {} end,EntIndex=function() return 1 end},
        {__index=def})
    function u:GetClass() return self.class end
    function u:Clip1() return self.ammo end
    function u:SetClip1(n) self.ammo=n end
    function u:SetNWInt(k,n) self.nw[k]=n end
    function u:GetNWInt(k,d) return self.nw[k] or d end
    u.SetNWString=u.SetNWInt;u.GetNWString=u.GetNWInt
    function u:PlaySnd(name) if name=='near' then self.reports=self.reports+1 end end
    function u:TakePrimaryAmmo(n) self.spent=self.spent+n;self.ammo=self.ammo-n end
    function u:RejectShell() self.shells=self.shells+1 end
    function u:PrimarySpread() self.recoil=self.recoil+1 end
    return u
end
function ParticleEffect(fx,_,_,weapon) weapon.flashes=weapon.flashes+1 end
function base:FireBullet()
    self.rounds=self.rounds+1
    if CLIENT then self.flashes=self.flashes+1 end
end
for _,count in ipairs({6,5}) do
    local class=count==6 and S.C.class or R.C.class
    local key=count==6 and 'weapon_revolver2' or R.C.base
    local source=read((count==6 and z or wfa..'/weapons/')..key..'.lua')
    SWEP=setmetatable({},{__index=base})
    for _,k in ipairs({'ShiftDrum','GetDrum','SetDrum','Shoot'}) do method(source,k) end
    native[key]=SWEP
    SWEP=setmetatable({},{__index=SWEP})
    dofile('lua/weapons/'..class..'/shared.lua')
    local srv,own,other=gun(class,SWEP),gun(class,SWEP),gun(class,SWEP)
    p.GetWeapon=function() return own end
    local s={p=p,gun=srv,mask=0,capacity=count}
    local owners=count==6 and S.owners or R.owners
    owners[p]=s
    local total=0
    for _,mode in ipairs({'solo','predicted','missed','rag','manual','reload'}) do
        game.SinglePlayer=function() return mode=='solo' end
        p.FakeRagdoll=nil
        realm(false);srv:InsertAmmo()
        realm(true);S.ReceiveDrum(class,hud)
        check(own.ammo==count and srv.ammo==count,'reload synchronization')
        for i=1,count do
            local last=i==count
            now=now+.34;cmd=mode=='manual' and 0 or cmd+1
            if mode=='rag' then p.FakeRagdoll=i%2==count%2 and {} or nil end
            local predict=mode~='solo' and not (last and mode=='missed')
            if predict then
                own:PrimaryAttack()
                first=false;own:PrimaryAttack();first=true
            end
            realm(false);packet=nil;srv:PrimaryAttack(mode=='rag')
            total=total+1
            check(srv.spent==total and srv.rounds==total and srv.ammo==count-i,'one native debit and bullet')
            check(S.Count(hud)==srv.ammo,'HUD matches server after rotation')
            realm(true)
            if not last then
                check(packet[1]=='hgwep shoot','preserve ordinary transport')
                if not predict then deliver(packet,own) end
                S.ReceiveDrum(class,hud)
            else
                check(packet[1]=='bz_schultz_last' and not packet.lossy,'one reliable final report')
                S.ReceiveDrum(class,hud)
                -- Reproduce the old ordering: HG replays a confirmed shot with
                -- override=true, but both revolvers find a spent first slot.
                if mode=='solo' then
                    local stale=gun(class,SWEP)
                    stale:SetDrum(table.Copy(hud))
                    deliver({'hgwep shoot',srv,true,false},stale)
                    check(stale.reports==0 and stale.LastPrimaryDryFire==now,'reproduce missing SP report on empty drum')
                end
                local debit,bullets=own.spent,own.rounds
                deliver(packet,own);deliver(packet,own)
                check(own.spent==debit and own.rounds==bullets and own.shooanim==2,'no new debit/bullet from report')
                lp={};deliver(packet,other);deliver(packet,other);lp=p
                check(other.reports==srv.BZLastSerial and other.recoil==other.reports,'one observer report')
            end
            check(own.ammo==srv.ammo and own.reports==total and own.recoil==total and own.flashes==total and own.shells==total,
                class..' '..mode..' round '..i..' missing or duplicate effects')
        end
        now=now+1;realm(false);packet=nil;srv:PrimaryAttack()
        check(not packet and srv.spent==total and srv.rounds==total,'dry trigger cannot confirm')
        realm(true)
    end
    owners[p]=nil
end
print('SCHULTZ I / II last shot',checks,'checks (native HG/WFA gates and replication, simulated engine)')
