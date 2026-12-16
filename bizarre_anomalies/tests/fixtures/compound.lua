-- Real TB hooks if an external source fixture is supplied. No live engine.
return function(R,p,src,check,events)
local fixture=os.getenv('BZ_TB_FIXTURE')
if not fixture then return end
local prior=THEBOYS
local mt=getmetatable(p); setmetatable(p,nil)
local timers,oldSimple=0,timer.Simple
timer.Simple=function() timers=timers+1 end
THEBOYS={Abilities={kimiko={regen={reviveDelay=5}}}}
dofile(fixture)
local tb=THEBOYS
local nw={}
local function set(_,k,v) nw[k]=v end
p.SetNWFloat,p.SetNWBool,p.SetNWInt,p.SetNWString=set,set,set,set
p.GetNWBool=function(_,key) return nw[key] or false end
p.StopSound=function() end
p.PrintMessage=function() end
p.Health=function() return 100 end
local function grant()
    p.TB={ability='kimiko',hasV=true,kdown=42,guardUntil=99,ptsdNext=8400,tier=2,virusEnds=5600}
    p.TBSaved={ability='kimiko',tier=2,hasV=true}
    p.organism.superfighter=true
end
local function hit()
    return events.EntityTakeDamage.TB_KimikoNoDeath(p,{GetDamage=function() return 100 end})
end
local rag={valid=true,GetPos=function() return Vector() end}
local function death()
    events.PostPostPlayerDeath.TB_KimikoRevive(p,rag)
end
grant()
check(hit()==true,'Kimiko absorbs while down')
death()
check(timers==1,'positive control native Kimiko timer normally scheduled')
timers=0
local oldFocus=R.Focus
R.Focus=function() return p end
check(R.Final(src,CurTime()) and not p.TB.ability and not p.TB.kdown and not p.organism.superfighter,'clear source of immortality and regeneration')
check(not p.TB.guardUntil and p.TB.virusEnds==5600 and hit()==nil,'ordinary damage and disease remain')
R.DropSource(src)
check(p.TB.ability=='kimiko' and p.TB.ptsdNext==8400 and not p.TB.guardUntil and not p.TB.kdown,'no restored active defense')
check(R.Final(src,CurTime()),'second application')
tb.BurnSerum(p)
R.DropSource(src)
check(not p.TBSaved and not p.TB,'no resurrection of burned serum')
grant()
check(R.Final(src,CurTime()),'suppress before death')
p.live=false
R.DropTarget(p,'death')
death()
check(timers==0 and not p.TBRevive and not p.TBSaved.ability,'no delayed Kimiko spawn')
OverrideSpawn=true; hook.Run('PlayerSpawn',p); OverrideSpawn=nil
check(not p.TBSaved.ability,'ignore technical restore')
p.live=true; hook.Run('PlayerSpawn',p)
check(p.TBSaved.ability=='kimiko' and timers==0,'native persistence only on independent spawn')
p.TB=nil; p.TBSaved=nil
R.Focus=oldFocus
hook.Remove('EntityTakeDamage','TB_KimikoNoDeath')
hook.Remove('PostPostPlayerDeath','TB_KimikoRevive')
dofile('tests/fixtures/compound_router.lua')(tb,check)
timer.Simple=oldSimple; THEBOYS=prior
setmetatable(p,mt)
print('Compound V native StopStates / Clear / BurnSerum / Kimiko veto & delayed spawn hook, mocked engine')
end
