if BZ.Dimension and BZ.Dimension.CloseTest then BZ.Dimension.CloseTest('reload') end
if BZ.Dimension and BZ.Dimension.Cleanup then BZ.Dimension.Cleanup('reload') end
local D={
    class='weapon_bz_dimension',panel='bz_dimension_panel',
    range=400, bidSeconds=10, revealSeconds=2.6, stakeCount=5, thickness=16, sizes={1000,768,512,384}, heights={[1000]=400,[768]=320,[512]=256,[384]=192}, spacing=500,
    -- Both sides use the same timeline. A rendered blackout, not this
    -- clock alone, authorizes the move into the room.
    fallAt=.30,closeTime=.78,openTime=.76,holdTime=.12
}
BZ.Dimension=D
-- Floor centre is the single reference for collision, rendering and spawns.
function D.Panels(c,size)
    local r,t,h=size/2,D.thickness/2,D.heights[size]/2
    return {
        {c-Vector(0,0,t),Vector(r+2*t,r+2*t,t)},
        {c+Vector(0,0,2*h+t),Vector(r+2*t,r+2*t,t)},
        {c+Vector(r+t,0,h),Vector(t,r+2*t,h)},
        {c+Vector(-r-t,0,h),Vector(t,r+2*t,h)},
        {c+Vector(0,r+t,h),Vector(r,t,h)},
        {c+Vector(0,-r-t,h),Vector(r,t,h)}
    }
end
function D.Inside(s,pos,margin)
    local r=s.size/2+margin
    local v=pos-s.center
    return math.abs(v.x)<=r and math.abs(v.y)<=r and v.z>=-margin and v.z<=D.heights[s.size]+margin
end

-- Server applies this to user commands, including the direction buttons
-- read by HG's ragdoll controller. Client predicts only on its MoveData,
-- so an already inverted command is never sent back over the wire.
function D.ReverseMovement(move,forward,side)
    local f,b,l,r=move:KeyDown(IN_FORWARD),move:KeyDown(IN_BACK),move:KeyDown(IN_MOVELEFT),move:KeyDown(IN_MOVERIGHT)
    if f~=b then
        move:SetButtons(bit.bxor(move:GetButtons(),IN_FORWARD+IN_BACK))
    end
    if l~=r then
        move:SetButtons(bit.bxor(move:GetButtons(),IN_MOVELEFT+IN_MOVERIGHT))
    end
    if move.SetForwardMove then
        move:SetForwardMove(-forward)
        move:SetSideMove(-side)
    else
        move:SetForwardSpeed(-forward)
        move:SetSideSpeed(-side)
    end
end

-- A direct trace wins. For a near miss, compare visible body points by
-- angular error. Trace each point with the real geometry still in place.
function D.Target(p)
    local origin,dir=p:EyePos(),p:GetAimVector()
    local tr=util.TraceLine({start=origin,endpos=origin+dir*D.range,mask=MASK_SHOT,filter=p})
    local function usable(q)
        if not IsValid(q) or q==p or not q:IsPlayer() or q:IsBot() or not q:Alive()
            or q:InVehicle() or D.members and D.members[q]
            or p:GetPos():DistToSqr(q:GetPos())>D.range^2 then return false end
        local b=BZ.Body(q)
        if not IsValid(b) or b:GetNoDraw() or CLIENT and b:IsDormant()
            or q:GetNetVar('disappearance',false) or q.Abnormalties_Invisible
            or BZ.Erasure and BZ.Erasure.IsActive(q) then return false end
        return true
    end
    local hit=BZ.PlayerOfBody(tr.Entity)
    if not tr.StartSolid and usable(hit) then return hit end
    local best,dot=nil,math.cos(math.rad(6))
    for _,q in ipairs(player.GetHumans()) do
        if usable(q) then
            local b=BZ.Body(q)
            for _,point in ipairs(b==q and {b:WorldSpaceCenter(),q:EyePos()} or {b:WorldSpaceCenter()}) do
                local delta=point-origin
                local n=delta:GetNormalized():Dot(dir)
                if n>dot and delta:LengthSqr()<=D.range^2 then
                    local sight=util.TraceLine({start=origin,endpos=point,filter=p,mask=MASK_SHOT})
                    if not sight.StartSolid and (not sight.Hit or sight.Entity==q or sight.Entity==b) then
                        best,dot=q,n
                    end
                end
            end
        end
    end
    return best
end
