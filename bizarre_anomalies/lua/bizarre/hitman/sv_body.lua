local H,S=BZ.Hitman,BZ.Schultz
local function stamina(native,p,o,dt)
    local s=H.Active(p)
    if not s or s.mask or o~=p.organism or s.x>=40 then return native(p,o,dt) end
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
    if not s or s.mask or o~=p.organism or s.x<=0 or s.inside then return native(p,o,dt) end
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
local function disarm(v)
    local body=BZ.Body(v)
    local w=S.Held(v)
    if body~=v and IsValid(v.ActiveWeapon) and v.ActiveWeapon:GetOwner()==v then w=v.ActiveWeapon end
    -- hg.drop respects NoDrop. bigNoDrop only governs automatic
    -- holstering of large guns, including several otherwise droppable WFAs.
    if not IsValid(w) or w:GetOwner()~=v or w.NoDrop then return false end
    local c=w:GetClass()
    if c=='weapon_hands_sh' or c=='weapon_hg_coolhands' or c=='weapon_fists' or H.Medical(w)
        or w.ScrappersSlot=='Food' or w.Food or w.Eat then return false end
    local hands=v:GetWeapon('weapon_hands_sh')
    if not IsValid(hands) then hands=v:GetWeapon('weapon_hg_coolhands') end
    if v.ActiveWeapon==w then v.ActiveWeapon=hands end
    local fake=w.fakeGun
    if IsValid(fake) and w.RemoveFake then w:RemoveFake() end
    if body~=v and fake and body.fakeGun==fake then
        body.fakeGun=nil
        if IsValid(body.weldHuy) then body.weldHuy:Remove();body.weldHuy=nil end
    end
    -- Use the same physical release as hg.drop, synchronously. Its deferred
    -- timer races the kick's own Fake timer and can restore the old gun.
    v:DropWeapon(w,nil,v:GetVelocity()+v:GetForward()*36)
    if not IsValid(w) or IsValid(w:GetOwner()) then return false end
    w.init,w.IsSpawned=true,true
    if body==v and IsValid(hands) then v:SelectWeapon(hands:GetClass()) end
    return true
end
-- HG sets LastAttack and AttackTime just before SetInAttack(true).
-- The same setter ends the trace window on a miss, block or holster.
function H.BeginSwing(s,w)
    s.swing={weapon=w,stamp=w:GetLastAttack(),masked=s.mask~=nil,
        hidden=s.vanish~=nil,exposure=s.x}
    if s.vanish then H.EndVanish(s) end
    if s.mask then
        local tr=hg.eyeTrace and hg.eyeTrace(s.p,w:GetAttackLength()+40,s.p)
        local victim=tr and BZ.PlayerOfBody(tr.Entity)
        if victim and victim~=s.p and victim:Alive() then H.Reveal(s) end
    end
end
local function artery(v,d,p)
    local o=v.organism
    local injure=hg.organism.input_list and hg.organism.input_list.arteria
    if not injure or not o or o.owner~=v or not o.alive or o.godmode or v:HasGodMode()
        or o.arteria==1 or not v:LookupBone('ValveBiped.Bip01_Neck1') then return end
    -- HG resolves true to the neck bone position on the actual character,
    -- including a conscious fake. Its input owns wounds, replication and
    -- subsequent blood loss. Never send another DamageInfo through HG.
    injure(o,'ValveBiped.Bip01_Neck1',2,d,'ValveBiped.Bip01_Neck1',p:GetAimVector(),true)
end
function H.Impact(ent,d)
    if d:GetDamage()<=0 then return end
    local p=d:GetAttacker()
    local v=BZ.PlayerOfBody(ent)
    if not v or p==v or not v:Alive() then return end
    local victim=H.Active(v)
    if victim and victim.mask and IsValid(p) then
        local attacker=BZ.PlayerOfBody(p) or p:GetOwner()
        if p:IsNPC() or p:IsNextBot() or IsValid(attacker) and attacker:IsPlayer() and attacker~=v then
            H.Reveal(victim)
        end
    end
    local s=H.Active(p)
    if not s then return end
    local masked=s.mask~=nil
    if masked then H.Reveal(s) end
    if not d:IsDamageType(DMG_SLASH+DMG_CLUB) then return end
    local w=d:GetInflictor()
    if s.kicking~=nil then
        if s.kicking==true and H.contact==s and d:IsDamageType(DMG_CLUB)
            and IsValid(w) and (w==p:GetWeapon('weapon_hands_sh') or w==p:GetWeapon('weapon_hg_coolhands'))
            and H.Behind(p,v) then
            -- Consume before DropWeapon can re-enter another damage handler.
            s.kicking=v
            if not disarm(v) then s.kicking=false end
        end
        return
    end
    if BZ.Body(v)~=ent or not IsValid(w) or w~=S.Held(p) or w:GetOwner()~=p or not H.Melee(w) then return end
    local swing=s.swing
    if swing and (w~=swing.weapon or not w:GetInAttack() or w:GetLastAttack()~=swing.stamp) then swing=nil end
    local first=swing and not swing.spent
    if swing then swing.spent=true end
    if not H.Behind(p,v) then return end
    if not masked and not (swing and swing.masked) and s.x<=10 then d:ScaleDamage(2) end
    if first and (swing.hidden or swing.masked) and swing.exposure==0 and H.Knife(w)
        and d:IsDamageType(DMG_SLASH) then
        -- Confirm only an actual, unredirected contact. A cancelled
        -- hit must not injure a protected body through the damage router.
        return function() artery(v,d,p) end
    end
end

function H.CancelKick(s)
    if s.kickBind then timer.Remove(s.kickBind);s.kickBind=nil end
    local token=s.kickToken
    local cb=IsValid(s.p) and s.p.CustomAnimCallbacks
    if cb and token and token.wrapper and cb[.33]==token.wrapper then cb[.33]=token.native end
    s.kickToken=nil
end

-- PlayerCanLegAttack runs before HG installs the exact animation table.
-- Inspect that registration once, on the next server frame. No metatable
-- override and no guess about when a stamina-scaled kick lands.
function H.BeginKick(s)
    H.CancelKick(s)
    if not s.vanish then return end
    local p=s.p
    local previous=p.CustomAnimCallbacks
    if H.debug then print('[HITMAN] kick armed',s.uid) end
    local token=setmetatable({},{__mode='v'})
    s.kickToken=token
    s.kickBind=H.id..'.Kick.'..s.serial
    H.EndVanish(s)
    timer.Create(s.kickBind,0,1,function()
        if s.kickToken~=token then return end
        s.kickBind=nil
        if not IsValid(p) or H.Active(p)~=s or not p:Alive() or IsValid(p.FakeRagdoll) then
            s.kickToken=nil
            return
        end
        local cb=p.CustomAnimCallbacks
        local anim=p:GetNWString('hg_CustomAnim','')
        local hit=cb and cb~=previous and cb[.33]
        if not hit or not (anim:find('^kick_pistol') or anim=='curbstomp_base') then
            if H.debug then print('[HITMAN] kick rejected, no new HG contact callback',s.uid,anim) end
            s.kickToken=nil
            return
        end
        local function contact(q,...)
            local s=H.Active(q)
            if not s or s.kickToken~=token or q.CustomAnimCallbacks~=cb
                or q:GetNWString('hg_CustomAnim','')~=anim or IsValid(q.FakeRagdoll) or not q:Alive() then
                return hit(q,...)
            end
            cb[.33]=hit
            s.kickToken=nil
            s.kicking=true
            local parent=H.contact
            H.contact=s
            local ok,out=pcall(hit,q,...)
            local regular,sounds=s.kicking==true or s.kicking==false,s.kickSounds
            if H.debug then print('[HITMAN] kick',s.uid,anim,regular and 'ordinary' or 'disarmed',s.kicking) end
            H.contact=parent
            s.kicking,s.kickSounds=nil,nil
            if not ok then error(out,0) end
            -- HG plays the swing before damage. Return it this same frame
            -- for props, misses and front hits. VANISH's exit is independent.
            if regular and sounds and IsValid(q) then
                for _,a in ipairs(sounds) do q:EmitSound(a.name,a.level,a.pitch,a.volume,a.channel) end
            end
            return out
        end
        token.wrapper,token.native=contact,hit
        cb[.33]=contact
    end)
end
