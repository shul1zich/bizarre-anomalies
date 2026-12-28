-- Adapter tests: Lua mocks, not Source/GMod.
SERVER=true; CLIENT=false; BZ={}; NULL={invalid=true}; vector_origin={}; angle_zero={}
local now=100; function CurTime() return now end
function IsValid(v) return type(v)=='table' and not v.invalid end
function isfunction(v) return type(v)=='function' end; function isnumber(v) return type(v)=='number' end; function isbool(v) return type(v)=='boolean' end
function math.Clamp(v,a,b) return math.max(a,math.min(b,v)) end
function ErrorNoHalt(s) error(s) end
local function noop() end
local h,t={},{}; hook={GetTable=function() return h end,Add=function(e,id,f) h[e]=h[e] or {}; h[e][id]=f end,Remove=function(e,id) if h[e] then h[e][id]=nil end end,Run=function(e,...) for _,f in pairs(h[e] or {}) do local a=f(...); if a~=nil then return a end end end}
timer={Create=function(id,_,__,f) t[id]=f end,Remove=function(id) t[id]=nil end,Exists=function(id) return t[id]~=nil end,Simple=noop}
util={AddNetworkString=noop}; local receivers,marks={},{}; local channel,markEntity
net={Start=function(n) channel=n end,WriteBool=noop,WriteEntity=function(e) markEntity=e end,Send=function(p) if channel=='bz_rage_hunter' then marks[#marks+1]={p,markEntity} end end,Receive=function(n,f) receivers[n]=f end}; concommand={Add=noop}; resource={AddFile=noop}; engine={TickCount=function() return 1 end}
DMG_BULLET=1; DMG_BUCKSHOT=2; DMG_CLUB=4; DMG_SLASH=8; DMG_CRUSH=16; DMG_DISSOLVE=32; HITGROUP_GENERIC=0; HITGROUP_HEAD=1; MOVETYPE_WALK=2; IN_ATTACK=1; IN_ATTACK2=2; IN_RELOAD=4
local meta={LegAttack=function(p) p.kick=p.organism.legstrength end}; function FindMetaTable() return meta end
weapons={GetStored=function() return {} end}; BZ.Body=function(p) return p end; BZ.PlayerOfBody=function(p) return IsValid(p) and p:IsPlayer() and p end
BZ.DamageGeometry={Capture=function(_,d,g) return {group=g or d.group,name=d.name} end,MapHit=noop}
local function player()
 local p={nw={},ws={},alive=true}; local o={owner=p,blood=5000,shock=20,analgesia=0,avgpain=40,pain=40,temperature=37,consciousness=1,needotrub=false,alive=true,o2={20},pulse=70,heartbeat=70,legstrength=1,stamina={40,max=180},immobilization=0.5,wounds={},arterialwounds={},disorientation=0,liver=.3,stomach=.2,intestines=.7,larm=0,rarm=0,lleg=0,rleg=0,brain=0,skull=0,heart=0,spine1=0,spine2=0,spine3=0}; p.organism=o
 function p:IsPlayer() return true end; function p:Alive() return self.alive end; function p:IsBot() return true end; function p:IsAdmin() return true end; function p:InVehicle() return false end; function p:GetMoveType() return MOVETYPE_WALK end; function p:GetMaterial() return '' end; function p:Nick() return 'tester' end
 function p:Kill() self.alive=false; hook.Run('PlayerDeath',self) end
 function p:GetTable() return self end; function p:LookupBone() return 1 end; p.EmitSound=noop
 function p:Give(c) local w={class=c,owner=self,nw={}}; function w:GetClass() return self.class end; function w:GetOwner() return self.owner end; function w:GetTable() return self end; function w:SetNWEntity(k,v) self.nw[k]=v end; w.SetNWFloat=w.SetNWEntity; function w:IsPlayer() return false end; self.ws[c]=w; self.active=w; return w end
 function p:GetWeapon(c) return self.ws[c] or NULL end; function p:HasWeapon(c) return self.ws[c]~=nil end; function p:StripWeapon(c) self.ws[c]=nil end; function p:GetWeapons() local a={} for _,w in pairs(self.ws) do a[#a+1]=w end return a end
 function p:GetActiveWeapon() return self.active or NULL end; function p:SetActiveWeapon(w) self.active=w end; function p:SelectWeapon(c) self.active=self:GetWeapon(c) end
 function p:SetNWFloat(k,v) self.nw[k]=v end; p.SetNWInt=p.SetNWFloat; p.SetNWBool=p.SetNWFloat; p.SetNWEntity=p.SetNWFloat; p.SetNWString=p.SetNWFloat
 function p:GetNWBool(k,d) local v=self.nw[k]; if v==nil then return d end; return v end; p.GetNWFloat=p.GetNWBool; p.GetNWInt=p.GetNWBool
 return p
end
local blood=function(p,o) o.blood=math.max(1,o.blood-(o.bleedStep or 0)); if o.blood<2400 then o.needotrub=true end; o.consciousness=math.min(o.consciousness,o.blood/3000) end
local pain=function(p,o) o.pain=o.avgpain; if o.shock>40 then o.needotrub=true end end
local pulse=function(p,o) if o.blood<1000 then o.heartstop=true end end
local lungs=function(p,o) if (o.brain or 0)>=0.7 then o.alive=false end end
local stamina=function(p,o) o.stamina[1]=math.max(0,o.stamina[1]-50) end
hg={organism={module={blood={noop,blood},pain={noop,pain},pulse={noop,pulse},lungs={noop,lungs},stamina={noop,stamina}},AddWoundManual=function(p,n,pos,ang,bone,time) table.insert(p.organism.wounds,{n/2,pos,ang,bone,time}) end},send_bareinfo=noop,send_organism=noop}
local main=function(p,o) o.needotrub=false; o.consciousness=1; for _,k in ipairs({'stamina','lungs','blood','pain','pulse'}) do hg.organism.module[k][2](p,o,0.1) end; o.otrub=o.needotrub; o.fake=o.blood<2700 or o.needotrub; if not o.alive then p:Kill() end end
local mov=function(p) p.seenBlood=p.organism.blood; p.seenShock=p.organism.shock; p.seenPain=p.organism.pain; p.seenImm=p.organism.immobilization end; local fake=function(p) if p.organism.blood<2900 or p.organism.fracture then return false end end
local native=function(p,d)
 p.nativeCalls=(p.nativeCalls or 0)+1
 p.lastDamage=d.amount
 if p.headWound then
  local o=p.organism
  o.skull=o.skull+.1; o.brain=o.brain+.05; o.wounds[#o.wounds+1]={19}
 end
 if p.testInjury then
  local o=p.organism; o.shock=70; o.painadd=90; o.immobilization=25
  if p.testInjury=='bleed' then o.wounds={{22}} end
  if p.testInjury=='trauma' then
   hg.organism.input_list.larmup(o); o.brain=.8; o.skull=1; o.heart=1; o.disorientation=9
   o.rarmamputated=true; o.rarm=1; o.internalBleed=6; o.arterialwounds={{12}}; table.insert(o.wounds,{22})
  end
  -- Match native shock-only Fake scheduling threshold in sv_input.lua.
  p.shockFall=o.shock>10*(o.otrub and 0.1 or 1)*1.5*(o.analgesia*4+1)
 end
 if p.reenterLoss then
  p.organism.blood=p.organism.blood-p.reenterLoss; p.reenterLoss=nil
  h['Org Think'].Main(p,p.organism,.00001)
 end
end
local function nativeHead(p) p:Kill() end
local function nativeFake(p) p.fell=true; p.FakeRagdoll={} end
local nativeBone=function(o) o.larm=1; o.larmdislocation=true; return .35 end
hg.organism.input_list={larmup=nativeBone}
local nativeStun=function(p) p.stunned=true; hg.Fake(p) end
hg.FakeUp=function(p,forced,instant)
 assert(forced==false and instant==false); p.attempts=(p.attempts or 0)+1
 if p.blockRise or hook.Run('Should Fake Up',p)~=nil then return false end
 p.FakeRagdoll=nil; p.rises=(p.rises or 0)+1; return true
end
hg.ExplodeHead=nativeHead; hg.BreakNeck=nativeHead; hg.Fake=nativeFake; hg.StunPlayer=nativeStun; hg.LightStunPlayer=nativeStun
hook.Add('Org Think','Main',main); hook.Add('SetupMove','HG(StartCommand)',mov); hook.Add('Should Fake Up','organism',fake); hook.Add('EntityTakeDamage','homigrad-damage',native)
dofile('lua/bizarre/sh_rage.lua'); dofile('lua/bizarre/sv_damage.lua'); dofile('lua/bizarre/sv_rage.lua')
local R,C=BZ.Rage,BZ.RageConfig
local function eq(a,b) assert(math.abs(a-b)<1e-6,tostring(a)..' ~= '..tostring(b)) end
local edge=R.New(5000,0); R.Advance(edge,4761,1,true); eq(R.SupportFor(edge.level),0); R.Advance(edge,4760,2,true); eq(edge.level,.20); eq(R.SupportFor(edge.level),1); R.Advance(edge,3801,3,true); assert(edge.phase==1 and edge.level<1); R.Advance(edge,3800,4,true); assert(edge.phase==2 and edge.level==1)
local s=R.New(5000,0); R.Advance(s,4400,1,true); eq(s.level,.5); R.Advance(s,4500,2,true); eq(s.level,.5); R.Advance(s,3700,3,true); assert(s.phase==2 and s.deadline==28); R.Advance(s,2000,9,true); eq(s.deadline,28); R.Advance(s,2000,29.75,true); eq(s.level,.5); assert(R.Advance(s,800,31.5,true)=='settle'); R.Advance(s,2900,80,true); assert(s.phase==4); R.Advance(s,3000,81,true); assert(s.phase==0)
local function tick(p,n) now=n; h['Org Think'].Main(p,p.organism,.1) end
local function pulse(n) now=n; t['BZ.Rage']() end
local inf={GetClass=function() return 'weapon_test' end,IsPlayer=function() return false end}; local pos={DistToSqr=function() return 0 end}
local function hit(group,attacker,kind) local d={amount=100,group=group,name=group==1 and 'head' or 'spine',attacker=attacker}; function d:GetDamage() return self.amount end; function d:ScaleDamage(n) self.amount=self.amount*n end; function d:SetDamage(n) self.amount=n end; d.SetDamageForce=noop; function d:GetInflictor() return inf end; function d:GetAttacker() return self.attacker or NULL end; function d:GetDamageType() return kind or DMG_BULLET end; function d:IsDamageType(n) return math.floor(n/(kind or DMG_BULLET))%2==1 end; function d:GetAmmoType() return 0 end; function d:GetDamagePosition() return pos end; return d end
local function damage(p,g,attacker,kind) local d=hit(g,attacker,kind); h.EntityTakeDamage['homigrad-damage'](p,d); return d end
local p=player(); receivers.bz_rage_sacrifice(0,p); eq(#p.organism.wounds,0); assert(R.Apply(p)); local gun=p:Give('weapon_test'); receivers.bz_rage_sacrifice(0,p); assert(p:GetActiveWeapon()==gun); eq(p.organism.blood,5000); eq(p.organism.wounds[1][1],32); eq(#p.organism.arterialwounds,0); assert(not R.Sacrifice(p)); p.organism.bleedStep=12; tick(p,101); eq(R.Level(p),.01); eq(R.Support(p),0); p.organism.bleedStep=0
-- Low rage receives normal trauma, shock and knockdown; it still keeps the real wounds.
assert(not p:HasWeapon(C.Class)); p.testInjury='trauma'; damage(p,2); p.testInjury=nil
local o=p.organism; eq(p.lastDamage,100); eq(o.larm,1); eq(o.brain,.8); eq(o.skull,1); eq(o.heart,1); eq(o.shock,70); assert(o.larmdislocation and p.shockFall); eq(o.rarm,1); assert(o.rarmamputated); eq(o.internalBleed,6); eq(#o.wounds,2); eq(#o.arterialwounds,1)
hg.LightStunPlayer(p); assert(p.stunned and p.FakeRagdoll); tick(p,102); assert(p:Alive()); pulse(102.1); assert(not p.rises)
-- 20% threshold repairs structural trauma once, and enables stable support.
o.bleedStep=228; tick(p,103); o.bleedStep=0; eq(R.Level(p),.20); eq(R.Support(p),1); eq(o.larm,0); eq(o.brain,0); eq(o.skull,0); assert(not o.larmdislocation); eq(o.rarm,1); assert(o.rarmamputated); eq(#o.wounds,2); eq(o.internalBleed,6); pulse(103.4); assert(not p.rises); p.blockRise=true; pulse(103.9); assert(p.attempts==1 and not p.rises); p.blockRise=false; tick(p,104.2); pulse(104.3); assert(p.rises==1)
-- No new trauma, normal wound/damage path, and no repeated healing of old injuries.
o.larm=.2; eq(hg.organism.input_list.larmup(o),.35); eq(o.larm,.2); p.testInjury='trauma'; damage(p,2); p.testInjury=nil; eq(p.lastDamage,100); eq(o.larm,.2); eq(o.brain,0); eq(o.rarm,1); eq(#o.wounds,3)
-- Native head trauma, peak-only private mark, delayed automatic rise, and full force.
o.bleedStep=560; tick(p,104.3); o.bleedStep=0; eq(R.Level(p),800/1200)
local attacker=player(); function p:IsBot() return false end; p.FakeRagdoll={}; local before=o.blood
local d=damage(p,1,attacker); eq(d.amount,100); eq(o.blood,before); eq(R.Level(p),800/1200)
o.bleedStep=400; tick(p,104.31); o.bleedStep=0; eq(R.Level(p),1); eq(R.Support(p),1); assert(marks[#marks][1]==p and marks[#marks][2]==attacker); pulse(104.5); assert(p.rises==1); tick(p,104.8); pulse(104.9); assert(p.rises==2)
local attacker2=player(); damage(p,2,attacker2); assert(marks[#marks][2]==attacker2); meta.LegAttack(p); eq(p.kick,5); eq(o.legstrength,1); local speed,punch,attack,kick,resist=R.Stats(1); eq(speed,2.2); eq(punch,6); eq(attack,3); eq(kick,5); eq(resist,.35); eq(p.lastDamage,65); eq(select(5,R.Stats(.99)),0)
local wound=o.wounds[1][1]; tick(p,105); eq(o.wounds[1][1],wound); eq(o.rarm,1)
p.organism.blood=450; tick(p,106); assert(p:Alive()); h.SetupMove['HG(StartCommand)'](p); eq(p.seenBlood,5000); eq(p.organism.blood,450); damage(p,1); eq(p.organism.blood,450); assert(p:Alive()); hg.ExplodeHead(p); assert(not p:Alive()); eq(p.organism.blood,450); assert(hg.ExplodeHead==nativeHead and hg.Fake==nativeFake and h['Org Think'].Main==main and not t['BZ.Rage'] and hg.organism.input_list.larmup==nativeBone and hg.LightStunPlayer==nativeStun)
-- Repeated native hitgroup notifications must not apply damage or blood loss.
p=player(); now=200; assert(R.Apply(p)); p.headWound=true; p.reenterLoss=37
local head=hit(1,attacker)
for i=1,2 do hook.Run('ScalePlayerDamage',p,1,head) end
eq(p.organism.blood,5000); assert(not p.nativeCalls)
h.EntityTakeDamage['homigrad-damage'](p,head)
eq(p.nativeCalls,1); eq(#p.organism.wounds,1); eq(p.organism.blood,4963)
eq(R.Level(p),37/1200); eq(p.organism.skull,.1); eq(p.organism.brain,.05)
for i=1,9 do damage(p,1) end; eq(p.nativeCalls,10); eq(p.organism.blood,4963)
assert(hg.ExplodeHead==nativeHead and hg.BreakNeck==nativeHead)
hg.BreakNeck(p); assert(not p:Alive()); eq(p.organism.blood,4963)
p=player(); now=205; assert(R.Apply(p)); p.headWound=true; p.reenterLoss=240
damage(p,1,attacker); eq(p.nativeCalls,1); eq(R.Level(p),.2); eq(p.organism.blood,4760)
eq(p.organism.skull,.1); eq(p.organism.brain,.05); R.Remove(p)
-- Z-City supplies fresh base speed and acceleration on every movement call.
local function motion(p,expected)
 local m={.75}; p.SpeedGainMul=240
 hook.Run('HG_MovementCalc',nil,nil,nil,p)
 hook.Run('HG_MovementCalc_2',m,p)
 eq(m[1],.75*expected); eq(p.SpeedGainMul,240*expected)
end
p=player(); now=210; assert(R.Apply(p)); motion(p,1)
p.organism.wounds={{12}}; p.organism.bleedStep=600
tick(p,211); motion(p,1.6); tick(p,212); motion(p,2.2); p.organism.bleedStep=0
p.headWound=true; p.reenterLoss=27; damage(p,1,attacker)
eq(p.nativeCalls,1); eq(p.organism.skull,.1); eq(p.organism.brain,.05)
eq(p.organism.blood,3773); eq(#p.organism.wounds,2)
tick(p,238.75); motion(p,1.6); tick(p,240.5); motion(p,1); R.Remove(p)
for _,method in ipairs({'death','remove'}) do
 p=player(); now=245; assert(R.Apply(p)); p.organism.bleedStep=1200
 tick(p,246); motion(p,2.2)
 if method=='death' then p:Kill() else R.Remove(p) end
 p.alive=true; motion(p,1); assert(not R.IsGranted(p))
end
-- Full blood exhaustion through native bleeding is fatal even at peak.
p=player(); now=300; assert(R.Apply(p)); assert(R.Sacrifice(p)); p.organism.bleedStep=1500; tick(p,301); eq(R.Level(p),1); p.organism.bleedStep=5000; tick(p,302); assert(not p:Alive()); eq(p.organism.blood,0)
-- Bandaging forces a rapid fade, private mark is cleared, and cooldown is native.
p=player(); function p:IsBot() return false end; now=400; assert(R.Apply(p)); damage(p,2,attacker); assert(R.Sacrifice(p)); p.organism.bleedStep=1500; tick(p,401); assert(marks[#marks][2]==attacker); p.organism.bleedStep=0; p.organism.wounds={}; tick(p,402); tick(p,403); eq(p.nw['BZ.Rage.FadeDuration'],1.5); assert(marks[#marks][2]==NULL); tick(p,404.5); eq(p.nw['BZ.Rage.Phase'],4); eq(R.Support(p),0); before=p.organism.blood; damage(p,1); eq(p.organism.blood,before); eq(p.lastDamage,100); p.organism.brain=.8; tick(p,405); assert(not p:Alive())
-- Critical blood loss during the fast collapse still settles at the end.
p=player(); now=500; assert(R.Apply(p)); p.organism.blood=800; p.organism.wounds={{1000}}; tick(p,501); tick(p,526); tick(p,529.4); assert(p:Alive()); tick(p,529.5); assert(not p:Alive())
-- Missing legs never get auto-stood, and first-hit shock is no longer suppressed.
p=player(); now=600; assert(R.Apply(p)); p.testInjury='bleed'; damage(p,2); assert(p.shockFall); eq(p.organism.analgesia,0); eq(R.Level(p),0); eq(R.Support(p),0); p.testInjury=nil; p.organism.bleedStep=1500; tick(p,601); p.organism.bleedStep=0; p.organism.llegamputated=true; p.FakeRagdoll={}; pulse(603); assert(not p.attempts); R.Remove(p)
-- One-time awakening heals only the enemy contribution, not self wounds or blood.
p=player(); now=700; assert(R.Apply(p)); assert(R.Sacrifice(p)); local o=p.organism
local selfWound=o.wounds[1]; o.bleedStep=12; tick(p,700.1); o.bleedStep=0; p.testInjury='trauma'; damage(p,2,attacker); p.testInjury=nil
local enemyWound=o.wounds[2]; local artery=o.arterialwounds[1]
eq(selfWound[1],32); eq(enemyWound[1],22); eq(artery[1],12)
-- Simulate another source adding to the same entry, and partial treatment.
enemyWound[1]=32; o.bleedStep=228; tick(p,701); o.bleedStep=0
eq(R.Level(p),.20); eq(selfWound[1],32); eq(enemyWound[1],14.4); eq(artery[1],2.4); eq(o.blood,4760); assert(o.rarmamputated)
tick(p,702); eq(enemyWound[1],14.4); R.Remove(p)
-- Other-player non-firearm wounds are eligible; self-inflicted ones remain.
p=player(); now=710; assert(R.Apply(p)); p.testInjury='bleed'; damage(p,2,attacker,DMG_SLASH); p.testInjury=nil
local o=p.organism; local enemy=o.wounds[1]; eq(enemy[1],22); o.bleedStep=240; tick(p,711); o.bleedStep=0; eq(enemy[1],4.4); R.Remove(p)
-- Regression: native damage synchronously runs Org Think Call before returning.
-- This used to clear the enemy ledger in advance(), then index nil at line 113.
p=player(); now=720; assert(R.Apply(p)); p.testInjury='bleed'; p.reenterLoss=240
local rd=damage(p,2,attacker); p.testInjury=nil
local o=p.organism; eq(o.blood,4760); eq(R.Level(p),.20); eq(o.wounds[1][1],4.4); eq(rd.amount,100)
for i=1,40 do damage(p,2,attacker) end
assert(p:Alive()); eq(p.lastDamage,100); R.Remove(p)
-- Peak reward and exact phase boundaries. Real bleeding is still unscaled.
p=player(); now=800; assert(R.Apply(p)); o=p.organism; o.wounds={{100}}; o.bleedStep=1200; tick(p,801); o.bleedStep=0
local ending=p.nw['BZ.Rage.End']; eq(ending,826); eq(o.blood,3800)
for i=1,40 do eq(damage(p,2,attacker).amount,65) end
local victim=player(); victim.alive=false; hook.Run('PlayerDeath',victim,nil,p)
eq(o.blood,4800); eq(p.nw['BZ.Rage.Blood'],4800); eq(p.nw['BZ.Rage.End'],ending+15)
local victim2=player(); victim2.alive=false; victim2.organism.alive=false; function victim2:GetPhysicsAttacker() return p end
hook.Run('PlayerDeath',victim2,nil,victim2); eq(o.blood,5000); eq(p.nw['BZ.Rage.End'],ending+30)
local suicide=player(); suicide.alive=false; function suicide:GetPhysicsAttacker() return p end
hook.Run('PlayerDeath',suicide,nil,suicide); eq(p.nw['BZ.Rage.End'],ending+30)
o.bleedStep=100; tick(p,802); o.bleedStep=0; eq(o.blood,4900)
local b=o.blood; damage(p,1,attacker); eq(o.blood,b)
-- Peak-only sprint collision. Native veto, brush models and non-sprinting players.
local V={}; V.__index=V
function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
function V.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__mul(a,b) return Vector(a.x*b,a.y*b,a.z*b) end
IN_SPEED=8; IN_DUCK=16; MASK_PLAYERSOLID=1
engine.TickInterval=function() return .015 end
function p:IsOnGround() return true end
function p:KeyDown(k) return k==IN_SPEED and self.sprint end
function p:GetWalkSpeed() return 85 end
function p:GetHull() return Vector(-16,-16,0),Vector(16,16,72) end
local door={model='models/door.mdl',noDraw=false}
function door:GetNoDraw() return self.noDraw end; function door:GetModel() return self.model end
local blasts=0
hgIsDoor=function(e) return e==door end
hgBlastThatDoor=function(e,v) assert(e==door and v.x==1000); blasts=blasts+1; e.noDraw=true end
util.IsValidProp=function(m) return m=='models/door.mdl' end
util.TraceHull=function(d) return {Hit=true,Entity=door} end
local mv={GetVelocity=function() return Vector(280,0,0) end,GetOrigin=function() return Vector(0,0,0) end}
local doorID='BZ.Rage.DoorRush'; local rush=h.SetupMove[doorID]
assert(rush); rush(p,mv); assert(blasts==0)
p.sprint=true; door.model='*1'; rush(p,mv); assert(blasts==0); door.model='models/door.mdl'
hook.Add('hg_CanDestroyDoor','veto',function() return false end); rush(p,mv); assert(blasts==0)
hook.Remove('hg_CanDestroyDoor','veto'); rush(p,mv); rush(p,mv); assert(blasts==1)
-- No peak reduction or reward in CRASH.
tick(p,ending+30+.1); eq(p.nw['BZ.Rage.Phase'],3); eq(damage(p,2,attacker).amount,100); assert(not h.SetupMove[doorID])
local before=o.blood; hook.Run('PlayerDeath',player(),nil,p); eq(o.blood,before); R.Remove(p)
print('RAGE: reentrant native bullet ledger, 80% external wound healing, 35% peak-only damage, kill reward cap, native bleeding, native head hits, speed and cleanup OK')
dofile('lua/bizarre/sh_debt.lua'); dofile('lua/bizarre/sv_debt.lua')
local D=BZ.Debt; p=player(); local hands=p:Give('weapon_hands_sh'); local gun=p:Give('weapon_test'); gun.NoHolster=true
now=220; assert(D.Apply(p)); assert(not t['BZ.Debt']); local function damage(p) local d=hit(2); h.EntityTakeDamage['homigrad-damage'](p,d); return d end
local d=damage(p); eq(d.amount,100); eq(p.lastDamage,100); assert(not D.IsLocked(p) and p.active==gun); eq(p.nw['BZ.Debt.Phase'],0)
assert(not D.Transfer(p)); assert(D.Activate(p)); assert(not D.Activate(p)); eq(p.nw['BZ.Debt.End'],250); assert(not D.Transfer(p)); assert(D.IsLocked(p) and p.active==hands and gun.NoHolster==false and p:HasWeapon('weapon_test'))
local cmd={removed={}}; function cmd:RemoveKey(k) self.removed[k]=true end; h.StartCommand['BZ.Debt'](p,cmd); assert(cmd.removed[IN_ATTACK] and cmd.removed[IN_ATTACK2]); assert(h.PlayerSwitchWeapon['BZ.Debt'](p,hands,gun)==true); assert(h.PlayerCanLegAttack['BZ.Debt'](p)==false)
local heard=0; sound={Play=function(path,at,level,pitch,vol) assert(path:match('transfer%.wav$') and level==78); heard=heard+1 end}; function p:GetPos() return 0 end
local oldHead=hg.ExplodeHead; local exploded=0; hg.ExplodeHead=function(q) assert(not q:Alive()); exploded=exploded+1 end
now=249; t['BZ.Debt'](); assert(D.IsLocked(p)); now=250; t['BZ.Debt'](); assert(not p:Alive() and heard==1 and exploded==1 and not D.IsLocked(p) and not t['BZ.Debt']); assert(gun.NoHolster)
hg.ExplodeHead=oldHead
p=player(); hands=p:Give('weapon_hands_sh'); gun=p:Give('weapon_test'); gun.NoHolster=true
now=310; assert(D.Apply(p)); assert(D.Activate(p)); eq(p.nw['BZ.Debt.End'],340)
now=311; eq(damage(p).amount,0); eq(p.nw['BZ.Debt.Hits'],1); eq(p.nw['BZ.Debt.Amount'],100); eq(p.nw['BZ.Debt.End'],340)
-- Test actual settlement state machine with a stub damage replay target.
local replayed={}; BZ.DamageGeometry.Resolve=function() return pos,vector_origin,pos end
ents={Create=function() return {SetNoDraw=noop,Spawn=noop,Remove=function(self) self.invalid=true end} end}
game={GetWorld=function() return {} end}; function DamageInfo() local d={}; function d:SetDamage(n) self.amount=n end; d.SetDamageType=noop; d.SetDamagePosition=noop; d.SetReportedPosition=noop; d.SetDamageForce=noop; d.SetAttacker=noop; d.SetInflictor=noop; d.SetAmmoType=noop; return d end
function p:TakeDamageInfo(d) replayed[#replayed+1]={target=self,amount=d.amount} end
now=340; eq(damage(p).amount,100); t['BZ.Debt'](); eq(#replayed,1); assert(replayed[1].target==p); eq(replayed[1].amount,100); eq(p.nw['BZ.Debt.End'],400); assert(not D.IsLocked(p) and p.active==gun and gun.NoHolster)
now=400; t['BZ.Debt'](); assert(D.Activate(p)); eq(damage(p).amount,0)
local target=player(); target.TakeDamageInfo=p.TakeDamageInfo; function p:GetShootPos() return 0 end; function p:GetAimVector() return 1 end; util.TraceLine=function() return {Entity=target} end
now=401; assert(D.Transfer(p)); assert(D.IsLocked(p)); assert(not D.Transfer(p)); t['BZ.Debt'](); eq(#replayed,2); assert(replayed[2].target==target); eq(replayed[2].amount,100); eq(p.nw['BZ.Debt.End'],461); assert(not D.IsLocked(p) and p.active==gun and gun.NoHolster); assert(not D.Activate(p)); eq(damage(p).amount,100)
now=461; t['BZ.Debt'](); assert(D.Activate(p)); assert(D.Remove(p)); assert(p.active==gun and gun.NoHolster and not D.IsLocked(p) and not t['BZ.Debt'])
print('DEBT: explicit activation, idle/cooldown damage, immediate hands lock, empty fatal expiry, self settlement, transfer settlement, 60s cooldown and cleanup OK')
dofile('lua/bizarre/sh_mirror.lua'); dofile('lua/bizarre/sv_mirror.lua'); local M=BZ.Mirror; p=player(); local q=player(); local w=p:Give(BZ.MirrorConfig.Class); M.AimTarget=function() return q end; now=300; assert(M.Select(w)); local pressed=true; cmd={KeyDown=function() return pressed end}; local function recall(n) now=n; h.StartCommand['BZ.Mirror.Active'](p,cmd) end
recall(301); recall(309); assert(not M.Recall(w)); pressed=false; recall(310); assert(w.nw['BZ.Mirror.RecallStart']==0); pressed=true; recall(311); recall(320.9); assert(p.nw['BZ.Mirror.Partner']==q); recall(321); assert(p.nw['BZ.Mirror.Partner']==NULL); eq(p.nw['BZ.Mirror.ReadyAt'],331); now=330; assert(not M.Select(w)); now=331; assert(M.Select(w)); M.Reset(); print('MIRROR: held R 10s, interruption resets, link stays until completion, 10s cooldown OK')
