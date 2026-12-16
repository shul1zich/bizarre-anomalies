-- Isolated EntityTakeDamage slot with the actual Compound V wrap() function.
return function(tb,check)
    local oldHook,oldTimer,oldDamage=hook,timer,BZ.Damage
    for _,before in ipairs({true,false}) do
        local native,super,consumer=0,0,0
        local slot={['homigrad-damage']=function() native=native+1 end}
        hook={GetTable=function() return {EntityTakeDamage=slot} end,
            Add=function(_,key,fn) slot[key]=fn end}
        timer={Exists=function() return false end,Create=function() end,Remove=function() end}
        tb.PreDamage=function() super=super+1 end
        local function consume(original,e,d)
            consumer=consumer+1
            return original(e,d)
        end
        if before then tb.TestWrap() end
        include('bizarre/sv_damage.lua')
        local D=BZ.Damage
        local function hit(n,c)
            slot['homigrad-damage']({},{GetInflictor=function() end})
            check(super==n and native==n and consumer==c,'damage handler order, TB first='..tostring(before)..' hit '..n)
        end
        D.Acquire('rage',consume)
        if not before then tb.TestWrap() end
        hit(1,1)
        tb.TestWrap()
        hit(2,2)
        D.Verify()
        D.Release('rage')
        hit(3,2)
        D.Acquire('rage',consume)
        tb.TestWrap()
        hit(4,3)
        D.Release('rage')
    end
    hook,timer,BZ.Damage=oldHook,oldTimer,oldDamage
end
