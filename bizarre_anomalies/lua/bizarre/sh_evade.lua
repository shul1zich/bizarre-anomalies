-- Stylish Evade. The server owns combat state; visual poses are original studies.
BZ.EvadeConfig={
    SoundMaster='bizarre_anomalies/evade/sandevistan_exit_original.mp3',
    SoundMono='bizarre_anomalies/evade/sandevistan_ac97417b_mono.wav',
    Window=3,Gap=0.5,MaxCapture=90,Stall=5,FireStep=0.025,SuccessCooldown=15,MissCooldown=10,
    PoseInterval=0.12,PoseLife=0.28,FinalLife=0.46,Distance=7,ChainDistance=0,Slide=0.065,Transition=0.045,
    RunSpeed=95,RunLife=0.12,RunTrailLife=0.18,
    TrailLife=0.32,TrailStep=0.032,TrailCount=5,SingleTrails=3,TrailAlpha=0.62,PoseBits=5,FinalFlag=16}
BZ.Evade=BZ.Evade or {}
-- Body space forward/left/up. Each group has a different rhythm, silhouette,
-- torso bend and hip travel. No imported animation or external model assets.
-- lean/chest describe separate spine segments, shift/travel the pelvis offset.
BZ.EvadePoses={
    -- THEATRICAL / Joseph: large bends and asymmetric gestures.
    {name='BACKBEND',side=0,lean={-1.10,0.12,0.82},chest={-0.65,0.15,0.9},head={0.55,0,1},turn=-18,drop=7,shift=0,travel=-3,support='L',arms={{-0.30,0.34,-1},{0.45,-0.25,-0.7},{0.30,-0.48,-0.8},{0.65,0.1,0.55}}},
    {name='CROSSSTEP',side=1,lean={-0.30,1.12,0.76},chest={-0.25,0.83,0.9},head={0.20,-0.35,1},turn=32,drop=5,shift=5,travel=1,support='L',arms={{0.32,0.42,-0.9},{0.65,-0.32,0.22},{-0.38,-0.28,-1},{0.15,-0.10,-1}}},
    {name='JOESTAR',side=-1,lean={-0.70,-0.86,0.8},chest={-0.48,-0.52,1},head={0.4,0.42,1},turn=-40,drop=6,shift=-5,travel=-1,support='R',arms={{0.35,0.30,-0.9},{0.72,-0.52,0.63},{-0.38,-0.45,-0.95},{0.5,0.15,-0.6}}},
    -- ELEGANT / Giorno: upright spine, controlled gliding and counter-rotation.
    {name='GLIDE',side=1,lean={0.12,0.52,1},chest={0.05,0.30,1},head={0,-0.20,1},turn=-24,drop=2,shift=4,travel=2,support='L',arms={{0.08,0.25,-1},{0.32,-0.16,-0.8},{-0.1,-0.28,-1},{0.48,0.16,-0.62}}},
    {name='PIROUETTE',side=-1,lean={0.25,-0.48,1},chest={-0.1,-0.22,1},head={0,0.18,1},turn=48,drop=3,shift=-4,travel=1,support='R',arms={{0.15,0.28,-1},{0.5,-0.4,-0.45},{-0.20,-0.35,-1},{0.22,0.10,-0.85}}},
    {name='GRACE',side=0,lean={-0.42,0.08,1},chest={-0.15,0.05,1},head={0.23,0,1},turn=-8,drop=1,shift=0,travel=-2,support='L',arms={{0.10,0.28,-1},{0.48,-0.32,-0.22},{0.05,-0.22,-1},{0.12,0.05,-1}}},
    -- STOIC / Jotaro: short deliberate shoulder slips, grounded low arms.
    {name='SLIP LEFT',side=1,lean={0.04,0.70,1},chest={0.04,0.50,1},head={0,-0.12,1},turn=12,drop=2,shift=3,travel=0,support='L',arms={{0.06,0.18,-1},{0.18,-0.08,-1},{0,-0.18,-1},{0.15,0.06,-1}}},
    {name='SLIP RIGHT',side=-1,lean={-0.10,-0.72,1},chest={-0.05,-0.48,1},head={0.05,0.15,1},turn=-14,drop=2,shift=-3,travel=0,support='R',arms={{0.04,0.19,-1},{0.17,-0.08,-1},{0.06,-0.18,-1},{0.2,0.08,-1}}},
    {name='COLD TURN',side=0,lean={0.24,0,1},chest={0.1,0.04,1},head={-0.12,0,1},turn=42,drop=5,shift=0,travel=1,support='R',arms={{0.15,0.22,-1},{0.25,-0.15,-0.85},{-0.1,-0.21,-1},{0.2,0.12,-0.9}}},
    -- TRICKSTER: deep duck and sharp reversals, suited to rapid bursts.
    {name='DIVE LEFT',side=1,lean={0.84,0.90,0.75},chest={0.65,0.65,0.82},head={-0.35,-0.24,1},turn=-32,drop=12,shift=4,travel=3,support='L',arms={{0.25,0.38,-1},{0.66,-0.3,0.25},{-0.28,-0.35,-1},{0.45,0.20,-0.6}}},
    {name='REVERSE',side=-1,lean={-0.92,-0.95,0.85},chest={-0.54,-0.65,1},head={0.36,0.25,1},turn=48,drop=6,shift=-5,travel=-2,support='R',arms={{-0.28,0.36,-1},{0.35,-0.14,-0.8},{0.30,-0.43,-0.8},{0.62,0.26,0.48}}},
    {name='LOW DUCK',side=0,lean={1.0,0.05,0.84},chest={0.75,-0.06,1},head={-0.45,0,1},turn=4,drop=15,shift=0,travel=4,support='L',arms={{0.3,0.25,-1},{0.62,-0.25,0.25},{0.15,-0.25,-1},{0.55,0.22,0.2}}}
}
BZ.EvadeStyles={
    {name='THEATRICAL',poses={1,2,3},final=3,weight=4},
    {name='ELEGANT',poses={4,5,6},final=6,weight=3},
    {name='STOIC',poses={7,8,9},final=9,weight=2},
    {name='TRICKSTER',poses={10,11,12},final=11,weight=3}
}
-- Prefer a lean away from the first incoming side; on subsequent rounds
-- select a different silhouette within the same style, not the same pose.
function BZ.EvadeChoosePose(style,previous,side,roll,older)
    local group=BZ.EvadeStyles[style]; local picks={}
    for _,i in ipairs(group.poses) do
        if i~=previous and i~=older and (previous or side==0 or BZ.EvadePoses[i].side==side) then picks[#picks+1]=i end
    end
    if #picks==0 then for _,i in ipairs(group.poses) do if i~=previous then picks[#picks+1]=i end end end
    -- Once in a burst, favor changing the direction of the torso.
    if previous then
        local oldSide=BZ.EvadePoses[previous].side
        if oldSide~=0 then for _,i in ipairs(picks) do if BZ.EvadePoses[i].side==-oldSide then return i end end end
    end
    return picks[(roll or 0)%#picks+1]
end

-- Replicated rollback switch: only the choreography changes, not networking,
-- immunity, aim, menus or afterimages. Previous recipes remain untouched.
if SERVER and CreateConVar then
    CreateConVar('bz_evade_legacy_poses','0',bit.bor(FCVAR_ARCHIVE,FCVAR_REPLICATED),'Use the Z-City Compat choreography (1 = previous)',0,1)
end
function BZ.EvadeLegacyPoses()
    local cv=GetConVar and GetConVar('bz_evade_legacy_poses')
    return cv and cv:GetBool() or false
end
function BZ.EvadeBurstPose(style,previous,side,roll,older)
    if not previous or BZ.EvadeLegacyPoses() then
        return BZ.EvadeChoosePose(style,previous,side,roll,older)
    end
    -- Cross-family transitions with a different silhouette, not simply the
    -- opposite side every time. Keep final stance tied to the initial style.
    local picks={}
    local old=BZ.EvadePoses[previous]
    for i,pose in ipairs(BZ.EvadePoses) do
        if i~=previous and i~=older and (pose.side~=old.side or math.abs(pose.drop-old.drop)>=5) then
            picks[#picks+1]=i
        end
    end
    return picks[(roll or 0)%#picks+1]
end
-- Stable upper-chest aim for a standing player (independent of cosmetic
-- client bone matrices). Use actual upper-body bones on a living ragdoll.
function BZ.EvadeAimPoint(p)
    local body=BZ.Body(p)
    if not IsValid(body) then body=p end
    if body~=p and body.LookupBone and body.GetBoneMatrix then
        local id=body:LookupBone('ValveBiped.Bip01_Spine4') or body:LookupBone('ValveBiped.Bip01_Spine2')
        local m=id and body:GetBoneMatrix(id)
        if m then return m:GetTranslation() end
    end
    local center=body:WorldSpaceCenter()
    if body==p and p.EyePos then return center+(p:EyePos()-center)*0.67 end
    return center
end

-- Aim at the previous dodge silhouette, but never at an unbounded world point.
-- Both realms derive the same small offset from the same pose ID.
local function aimOffset(p,idx)
    local r=BZ.EvadePoses[idx or 0]
    if not r or not p.GetForward or BZ.Body(p)~=p then return nil end
    local f=p:GetForward()
    local side=math.max(-9,math.min(9,r.shift*0.75+r.lean[2]*4))
    local z=math.max(-5,math.min(7,3-r.drop*0.58))
    return Vector(-f.y*side,f.x*side,z)
end
local function currentOffset(c,now)
    if not c.aimTo then return end
    local t=math.max(0,math.min(1,(now-c.aimAt)/0.10))
    t=t*t*(3-2*t)
    return c.aimFrom+(c.aimTo-c.aimFrom)*t
end
function BZ.EvadeAimStep(c,p,idx,now)
    local off=aimOffset(p,c.aimPose or idx)
    c.aimPose=idx
    if not off then c.aimTo=nil; return end
    c.aimFrom=currentOffset(c,now) or off*0
    c.aimTo=off; c.aimAt=now
end
function BZ.EvadeTrackedPoint(c,p,now)
    local at=BZ.EvadeAimPoint(p)
    local off=c and currentOffset(c,now)
    return off and BZ.Body(p)==p and at+off or at
end
function BZ.EvadeSmoothAngle(c,desired,initial,now)
    if not LerpAngle then return desired end
    local dt=math.max(0,math.min(0.1,now-(c.angleAt or now-0.016)))
    c.angleAt=now
    c.angle=LerpAngle(1-math.exp(-dt*20),c.angle or initial or desired,desired)
    return c.angle
end
