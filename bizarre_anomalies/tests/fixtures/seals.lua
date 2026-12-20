return function(R,s,q,step,check)
    local p,gun=s.p,s.gun
    local function hit()
        return {GetAttacker=function() return p end,GetInflictor=function() return gun end,
            GetDamage=function() return 20 end,IsBulletDamage=function() return true end}
    end
    step(.12)
    check(s.shown==6,'empty seals for unmarked sight')
    local d=hit()
    hook.Run('HomigradDamage',q,d,1,q,0)
    check(not s.marks[q],'no cancelled hit')
    hook.Run('HomigradDamage',q,d,1,q,1)
    hook.Run('HomigradDamage',q,d,1,q,1)
    hook.Run('PostEntityTakeDamage',q,d,true)
    local m=s.marks[q]
    check(m and m.n==1,'one registered wound, no duplicate')
    local function medicine()
        local med={valid=true,Category='ZCity Medicine',modeValues={2}}
        function med:GetClass() return 'weapon_bandage_sh' end
        function med:GetOwner() return q end
        function med:GetTable() return self end
        function med:Heal(target)
            if self.use then self.modeValues[1]=self.modeValues[1]-1; return true end
        end
        return med
    end
    local med=medicine()
    local raw=med.Heal
    BZ.Schultz.ObserveMedicine(q,med)
    med:Heal(q)
    check(not m.heal,'attempt without treatment')
    med.use=true; med:Heal(q)
    check(m.heal==CurTime()+1 and m.mode==m.heal,'confirmed treatment aura')
    step(1.05)
    check(not m.heal and m.mode==0 and m.n==1,'aura expires without spending seal')
    med:Heal(q)
    check(m.heal==CurTime()+1,'second treatment')
    step(1.1)
    hook.Run('HomigradDamage',q,hit(),1,q,1)
    check(m.n==2,'second wound')
    local old,mat,ray,trace=gun.GetTrace,q.GetBoneMatrix,util.IntersectRayWithOBB,util.TraceLine
    q.GetHitboxSet=function() return 0 end
    q.GetHitBoxCount=function() return 1 end
    q.GetHitBoxBounds=function() return Vector(-4,-4,-4),Vector(4,4,4) end
    function q:GetBoneMatrix(i)
        local b=mat(self,i); b.GetAngles=function() return Angle() end; return b
    end
    util.TraceLine=function(t) return {HitWorld=true,Hit=true,HitPos=t.endpos} end
    local calls=0
    util.IntersectRayWithOBB=function(src,dir,point)
        calls=calls+1
        if dir.x>0 then return point end
    end
    step(.09)
    check(m.mode==-1 and calls==1 and s.shown==0,'barrel through wall, no identifying count')
    gun.GetTrace=function() return p:EyePos(),Angle(0,180,0) end
    step(.09)
    check(m.mode==0 and calls==1,'aura closes with barrel')
    gun.GetTrace,q.GetBoneMatrix,util.IntersectRayWithOBB,util.TraceLine=old,mat,ray,trace
    q.GetHitboxSet=nil; q.GetHitBoxCount=nil; q.GetHitBoxBounds=nil
    R.Unmark(s,q)
    check(med.Heal==raw,'medicine listener restored')
end
