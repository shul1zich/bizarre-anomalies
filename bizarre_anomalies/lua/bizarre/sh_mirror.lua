-- Shared targeting only. No state from other anomaly classes is modified.
BZ.MirrorConfig={Class='weapon_bz_mirror',Range=2500,Cooldown=10,Recall=10}
BZ.Mirror=BZ.Mirror or {}
BZ.Mirror.PlayerOf=BZ.PlayerOfBody
function BZ.Mirror.AimTarget(p)
    if not IsValid(p) or not p:Alive() then return nil end
    local body=BZ.Body(p)
    if body~=p then return nil end
    local origin=p:GetShootPos()
    local tr=util.TraceLine({start=origin,endpos=origin+p:GetAimVector()*BZ.MirrorConfig.Range,mask=MASK_SHOT,filter=p})
    local q=BZ.Mirror.PlayerOf(tr.Entity)
    if IsValid(q) and q~=p and q:Alive() then return q end
end
