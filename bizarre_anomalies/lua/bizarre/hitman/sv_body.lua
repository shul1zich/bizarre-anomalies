local H,S=BZ.Hitman,BZ.Schultz
local function stamina(native,p,o,dt)
    local s=H.Active(p)
    if not s or o~=p.organism or s.x>=40 then return native(p,o,dt) end
    local old=p.StaminaExhaustMul
    p.StaminaExhaustMul=(old or 1)*(1-.75*H.Bonus(s.x))
    local ok,err=pcall(native,p,o,dt)
    p.StaminaExhaustMul=old
    if not ok then error(err,0) end
end
-- Z-City recomputes pain from avgpain immediately before pulse and derives
-- otrub/fake afterwards. Apply the extra sensory load *only* to that pulse.
-- No fictitious wound, lasting shock, reset of analgesia or injury snapshot.
local function pulse(native,p,o,dt)
    local s=H.Active(p)
    if not s or o~=p.organism or s.x<=0 or s.inside then return native(p,o,dt) end
    local pain,shock=o.pain,o.shock
    local pressure=H.Smooth(s.x/100)
    local extra=pressure*96*math.max(0,1-(o.analgesia or 0))
    local panic=pressure*32
    s.inside=true
    o.pain=pain+extra
    o.shock=shock+panic
    local ok,err=pcall(native,p,o,dt)
    o.pain=math.max(0,o.pain-extra)
    o.shock=math.max(0,o.shock-panic)
    s.inside=nil
    if not ok then error(err,0) end
    if s.x>=100 and H.Active(p)==s then
        o.needotrub=true
        o.needfake=true
    end
end
function H.Physiology(enable)
    if not enable then
        if H.popPulse then H.popPulse(); H.popStamina() end
        H.popPulse,H.popStamina=nil,nil
        return
    end
    local m=hg and hg.organism and hg.organism.module
    if not m or not m.stamina or not m.pulse or not m.stamina[2] or not m.pulse[2] then return false end
    H.popStamina=BZ.Damage.Layer(m.stamina,stamina)
    H.popPulse=BZ.Damage.Layer(m.pulse,pulse)
    return true
end
function H.Stress(s,t,dt)
    local p=s.p
    if s.x>=40 and not p.organism.otrub and (s.shakeAt or 0)<=t then
        local a=H.Smooth((s.x-40)/40)
        p:ViewPunch(Angle(math.Rand(-.42,.42)*a,math.Rand(-.64,.64)*a,0))
        s.shakeAt=t+.15
    end
    if s.x<80 then s.harm=0; return end
    s.harm=(s.harm or 0)+dt*(s.x>=100 and 17 or 2+(s.x-80)*.2)
    if s.harm<2 then return end
    local amount=math.floor(s.harm)
    s.harm=s.harm-amount
    -- HG redirects hits on a Fake to a prop with a separate Source HP pool.
    -- Internal collapse belongs to the patient, not that disposable prop.
    local o=p.organism
    if o.godmode or p:HasGodMode() then return end
    local hp=p:Health()-amount
    if hp<=0 then p:Kill(); return end
    p:SetHealth(hp)
    o.health=hp
end

function H.Behind(p,v)
    local body=BZ.Body(v)
    local delta=BZ.Body(p):WorldSpaceCenter()-body:WorldSpaceCenter()
    if delta:LengthSqr()>155^2 then return false end
    local l,r=S.BonePoint(body,'L_UpperArm'),S.BonePoint(body,'R_UpperArm')
    local hip,neck=S.BonePoint(body,'Pelvis'),S.BonePoint(body,'Neck1')
    if l and r and hip and neck then
        local axis=(neck-hip):Cross(r-l)
        if axis:LengthSqr()>1 then return delta:GetNormalized():Dot(axis:GetNormalized())<-.5 end
    end
    if body~=v then return false end
    return delta:GetNormalized():Dot(v:GetAngles():Forward())<-.5
end
local function disarm(s,v)
    local w=S.Held(v)
    if not IsValid(w) or w:GetOwner()~=v or w.NoDrop or w.bigNoDrop then return end
    local c=w:GetClass()
    if c=='weapon_hands_sh' or c=='weapon_hg_coolhands' or c=='weapon_fists' or H.Medical(w)
        or w.ScrappersSlot=='Food' or w.Food or w.Eat then return end
    if v.ActiveWeapon==w then v.ActiveWeapon=v:GetWeapon('weapon_hands_sh') end
    if IsValid(w.fakeGun) and w.RemoveFake then w:RemoveFake() end
    -- One physical release before HG schedules the knockdown. Leave all
    -- later impacts, fuse behaviour and pickup decisions to the engine.
    v:DropWeapon(w,nil,v:GetVelocity()+v:GetForward()*36)
end
function H.Impact(ent,d)
    local p=d:GetAttacker()
    local s=H.Active(p)
    if not s or d:GetDamage()<=0 or not d:IsDamageType(DMG_SLASH+DMG_CLUB) then return end
    local v=BZ.PlayerOfBody(ent)
    if not v or p==v or not v:Alive() or BZ.Body(v)~=ent then return end
    if s.kicking then
        if s.kicking==true and H.Behind(p,v) then
            s.kicking=v
            disarm(s,v)
        end
        return
    end
    local w=d:GetInflictor()
    if s.x>0 or not IsValid(w) or w~=S.Held(p) or w:GetOwner()~=p or not H.Melee(w) then return end
    if H.Behind(p,v) then d:ScaleDamage(2) end
end
-- Scope the proof of contact to the real Z-City 0.33 animation event. No
-- second trace, proximity guess or timer that could mistake a later punch.
function H.BindKick(s)
    local p=s.p
    local play=p.PlayCustomAnims
    if not play then return end
    s.rawKick=rawget(p:GetTable(),'PlayCustomAnims')
    s.kickBridge=function(self,anim,auto,speed,look,adjust,callbacks,...)
        local kick=type(anim)=='string' and (anim:find('^kick_pistol') or anim=='curbstomp_base')
        local hit=kick and type(callbacks)=='table' and callbacks[.33]
        if hit and H.Active(self)==s and (s.vanish or (s.kickUntil or 0)>CurTime()) then
            s.kickUntil=nil
            H.EndVanish(s)
            local token=s.serial
            callbacks[.33]=function(q,...)
                local current=H.Active(q)
                if not current or current.serial~=token then return hit(q,...) end
                current.kicking=true
                H.contact=current
                local ok,out=pcall(hit,q,...)
                local regular,sounds=current.kicking==true,current.kickSounds
                H.contact=nil
                current.kicking,current.kickSounds=nil,nil
                if not ok then error(out,0) end
                -- HG emits the swing and impact before delivering damage.
                -- Replay them this same frame for front hits, props and misses.
                if regular and sounds and IsValid(q) then
                    for _,a in ipairs(sounds) do q:EmitSound(a.name,a.level,a.pitch,a.volume,a.channel) end
                end
                return out
            end
        end
        return play(self,anim,auto,speed,look,adjust,callbacks,...)
    end
    p.PlayCustomAnims=s.kickBridge
end
function H.UnbindKick(s)
    if s.kickBridge and IsValid(s.p) and s.p.PlayCustomAnims==s.kickBridge then s.p.PlayCustomAnims=s.rawKick end
    s.kickBridge,s.rawKick=nil,nil
end
