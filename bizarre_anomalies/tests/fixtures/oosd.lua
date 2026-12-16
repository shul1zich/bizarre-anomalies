-- Real SetPlayerClass / PlayerClassEvent, modelled third-party contracts
-- from the supplied source excerpts. No assumption of a mounted OOSD.
return function(R,actor,_,src,check,step)
local list,focus=player.classList,R.Focus
local savedGlobal,savedId=GetGlobalEntity,util.NetworkStringToID
local oldNet,oldSend,oldBC=net.Start,net.Send,net.Broadcast
local packet,closed,stopped=nil,0,0
net.Start=function(id) packet=id end
net.Send=function() if packet=='oosd_union_offer_close' then closed=closed+1 end end
net.Broadcast=function() if packet=='bz_rev_ritual_stop' then stopped=stopped+1 end end
util.NetworkStringToID=function() return 1 end
local function character(i)
    local p=actor(i)
    setmetatable(p,nil)
    for k,v in pairs(BZPlayerMeta) do p[k]=v end
    p.flags={}
    function p:SetNWBool(k,v) self.flags[k]=v end
    function p:GetNWBool(k) return self.flags[k] or false end
    function p:SetMoveType(k) self.move=k end
    function p:SetActiveWeapon(w) self.held=w end
    function p:SelectWeapon(c) self.held=self.inv[c] end
    return p
end
local v,h,q=character(5300),character(5400),character(5500)
local target=h
R.Focus=function() return target end
player.classList=BZClasses
local restores,ending=0,0
local function on() restores=restores+1 end
local function off(p)
    check(not p.VK_ZmeiState and not q.VK_HeldBy,'release before class removal')
end
BZClasses.gladvalakas={On=on}
BZClasses.vihorkov={On=on,Off=off}
v:SetPlayerClass('gladvalakas'); h:SetPlayerClass('vihorkov')
local w={valid=true,GetClass=function() return 'weapon_vihorkov_hands' end}
local book={valid=true,GetClass=function() return 'weapon_oosd_book' end}
h.inv[w:GetClass()]=w
h.held=w; h.VK_ZmeiState={}; w.VK_Victim=q; q.VK_HeldBy=h
function w:VK_Stop(aborted)
    assert(aborted)
    if self.VK_Victim and self.VK_Victim.VK_HeldBy==h then self.VK_Victim.VK_HeldBy=nil end
    self.VK_Victim=nil
end
Vihorkov={OnClassOff=function(p) p.VK_ZmeiState=nil; w:VK_Stop(true) end,HWActive={vih=h}}
GladValakas={Session={val=v},Locked={[v]=true}}
function GladValakas.OnValakasOff(p)
    assert(p==v)
    GladValakas.Session=nil
end
function GladValakas.Unlock(p) GladValakas.Locked[p]=nil end
local function session() return {val=v,vih=h} end
for _,p in ipairs({v,h}) do
    p.OOSD_LevBase=Vector(100)
    p:SetNWBool('OOSD_Levitating',true)
end
v:SetNWBool('OOSD_OfferPending',true); h:SetNWBool('OOSD_OnShip',true)
local active=true
OOSDUnion={Offer=session(),Event=session(),Active=function() return active end,
    IsMember=function(p) return p==v or p==h end,EndUnion=function() ending=ending+1; active=false end,NextPropose=1234}
GetGlobalEntity=function(k) if k=='OOSD_UnionVal' then return v end return h end
local sounds={}
OOSDSound={Play=function(_,path) return path end,Stop=function(k) sounds[k]=true end}
R.WatchUnion()
local play=assert(load('return function(p) local handle=OOSDSound.Play(p,31); return handle end','@lua/oosd_union/sv_union.lua'))()
check(play(v)==31 and OOSDSound.Play(v,32)==32,'sound handles preserved')
check(R.Final(src,CurTime()),'interrupt VK')
check(h.PlayerClassName=='none' and v.PlayerClassName=='gladvalakas' and not q.VK_HeldBy,'peer unaffected')
if Vihorkov.HWActive.vih.PlayerClassName~='vihorkov' then Vihorkov.HWActive=nil end
check(not Vihorkov.HWActive and GladValakas.Session.val==v,'homework loses initiator, listener leaves track alone')
check(not OOSDUnion.Event and not OOSDUnion.Offer and ending==1 and OOSDUnion.NextPropose==1234,'union and cooldown')
check(stopped==1 and closed==1 and sounds[31] and not sounds[32] and not v.flags.OOSD_OfferPending,'specific network and audio cleanup')
check(h.flags.OOSD_OnShip and not h.flags.OOSD_Levitating and not v.flags.OOSD_Levitating
    and h.OOSD_LevDone and v.OOSD_LevDone and v:GetPos().x==100 and h:GetPos().x==100,'both land, no ship mutation')
check(hook.Run('PlayerSwitchWeapon',h,nil,w) and hook.Run('PlayerSwitchWeapon',h,nil,book),'block both late weapons')
w.VK_Victim=q; q.VK_HeldBy=h; h.held=book
hook.Run('WeaponEquip',book,h)
step(.016)
check(not w.VK_Victim and not q.VK_HeldBy and h.held~=book,'late grab and equip cleared')
R.DropSource(src)
check(h.PlayerClassName=='vihorkov' and restores==3 and not OOSDUnion.Event,'restore once without event')
OOSDUnion.Event={val=q,vih=h}; OOSDUnion.Offer={val=q,vih=h}
target=v
check(R.Final(src,CurTime()) and not GladValakas.Session and not GladValakas.Locked[v],'owner track end')
check(stopped==1 and closed==1 and OOSDUnion.Event.val==q and OOSDUnion.Offer.val==q,'unrelated union preserved')
v:SetPlayerClass('other')
R.DropSource(src)
check(v.PlayerClassName=='other' and restores==3,'outside role change wins')
R.UnwatchUnion()
OOSDUnion,Vihorkov,GladValakas,OOSDSound=nil,nil,nil,nil
player.classList=list; R.Focus=focus
GetGlobalEntity,util.NetworkStringToID=savedGlobal,savedId
net.Start,net.Send,net.Broadcast=oldNet,oldSend,oldBC
print('Z-City class lifecycle / supplied OOSD contract simulations, including delayed grab and ritual cleanup')
end
