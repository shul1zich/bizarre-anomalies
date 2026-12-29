-- Z-CITY API verified against commit 80016e74af5d7863c432d53ed73be2be7d94523f.
BZ.ZCity = BZ.ZCity or {}
local Z = BZ.ZCity
function Z.Ready(p)
    local org = IsValid(p) and p.organism
    return type(org) == 'table' and org.owner == p and hg and hg.organism
        and isfunction(hg.organism.AmputateLimb) and isfunction(hg.GetCurrentCharacter)
        and isfunction(hg.Fake) and isnumber(org.avgpain) and isnumber(org.painadd)
end
function Z.Pain(host, captive)
    if not Z.Ready(host) then return end
    local org = host.organism
    -- Use Z-CITY's own pain simulation; no health damage or artificial wounds.
    org.painadd = math.max(org.painadd, math.Clamp(BZ.Config.PainTarget-org.avgpain,0,150))
    if org.otrub or (host.phrCld or 0)>CurTime() then return end
    local ent = hg.GetCurrentCharacter(host)
    if not IsValid(ent) then return end
    -- The phrase tables in sv_phrases.lua are local, not an exported API.
    local female = isfunction(ThatPlyIsFemale) and ThatPlyIsFemale(host)
    local phrase
    if org.pain > 100 then
        phrase = string.format('vo/npc/%s01/moan0%d.wav',female and 'female' or 'male',math.random(1,5))
    elseif female then
        phrase = ({'vo/npc/female01/pain09.wav','vo/npc/female01/pain06.wav','vo/npc/female01/ow02.wav'})[math.random(3)]
    else
        phrase = string.format('vo/npc/male01/pain0%d.wav',math.random(7,9))
    end
    local replacement, muffed, pitch = hook.Run('HG_ReplacePhrase',host,phrase,false,nil)
    if isstring(replacement) then phrase = replacement end
    if not isstring(phrase) then return end
    ent:EmitSound(phrase,muffed and 65 or 75,host.VoicePitch or 100,1,CHAN_AUTO,0,pitch and 56 or muffed and 14 or 0)
    host.phrCld = CurTime()+math.max(SoundDuration(phrase) or 0,1)
    host.lastPhr = phrase
end
local limbs={lleg='ValveBiped.Bip01_L_Calf',rleg='ValveBiped.Bip01_R_Calf',larm='ValveBiped.Bip01_L_Forearm',rarm='ValveBiped.Bip01_R_Forearm'}
function Z.Fake(p)
    if not Z.Ready(p) or not p:Alive() then return nil end
    if IsValid(p.FakeRagdoll) then return p.FakeRagdoll end
    if p:GetMoveType()==MOVETYPE_NONE then p:SetMoveType(MOVETYPE_WALK) end
    local ok,err=pcall(hg.Fake,p,nil,true,true)
    if not ok then ErrorNoHalt('[BZR] hg.Fake: '..tostring(err)..'\n') end
    return IsValid(p.FakeRagdoll) and p.FakeRagdoll or nil
end
-- A lethal hit may already have produced a death ragdoll. In that case
-- detach the bones on that body only, without writing to a new organism.
function Z.DetachLimb(body,limb,handled)
    if not body:IsRagdoll() or not isfunction(Gib_RemoveBone) then return end
    local bone=limbs[limb] and body:LookupBone(limbs[limb])
    local phys=bone and body:TranslateBoneToPhysBone(bone)
    if not phys or phys<0 or body.gibRemove and body.gibRemove[phys] then return end
    local ok,why=pcall(Gib_RemoveBone,body,bone,phys,handled)
    if not ok then ErrorNoHalt('[BZR] Gib_RemoveBone: '..tostring(why)..'\n') end
end
function Z.Amputate(p,list)
    if not Z.Ready(p) then return 0 end
    local body=Z.Fake(p) or hg.GetCurrentCharacter(p)
    if not IsValid(body) then return 0 end
    local n=0
    for _,limb in ipairs(list) do
        local org=p.organism
        local bone=limbs[limb]
        if org[limb..'amputated']==true then n=n+1
        elseif bone and org[limb..'amputated']~=nil and p:LookupBone(bone) and body:LookupBone(bone) then
            local ok,err=pcall(hg.organism.AmputateLimb,org,limb)
            if not ok then p.fullsend=true; ErrorNoHalt('[BZR] Amputate '..limb..': '..tostring(err)..'\n') end
            if org[limb..'amputated']==true then
                n=n+1
                Z.DetachLimb(body,limb,true)
            end
        else ErrorNoHalt('[BZR] Missing organism limb/bone '..limb..'\n') end
    end
    p.organism.stun=math.max(p.organism.stun or 0,CurTime()+3)
    return n
end
function Z.ExitBlood(p)
    local body=hg.GetCurrentCharacter(p)
    -- Z-CITY's visual-only particle message, no damage or artificial wound.
    if IsValid(body) and util.NetworkStringToID('hg_bloodimpact')~=0 then
        net.Start('hg_bloodimpact'); net.WriteVector(body:WorldSpaceCenter()); net.WriteVector(Vector(0,0,0.12)); net.WriteFloat(2); net.WriteInt(6,8); net.Broadcast()
    end
end
