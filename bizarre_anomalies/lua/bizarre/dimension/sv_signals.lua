-- Z-City sends these effects separately, sometimes to every client
-- (including clients which do not receive the source entity). Scope only
-- known messages, by entity / impact and, for ZB netvars, key. No broad
-- replacement of Broadcast or of the third-party damage callbacks.
local D=BZ.Dimension
local fields={
    ['Player Ragdoll']='WriteEntity',addfountain='WriteEntity',bloodsquirt='WriteEntity',
    bloodsquirt2='WriteEntity',bloody_decal_1='WriteEntity',
    hg_bloodimpact='WriteVector',organism_send='WriteTable',melee_attack='WriteEntity',
    zbNetVarSet='WriteUInt',zbNetVarDelta='WriteUInt'
}
local bodyVars={
    wounds=true,arterialwounds=true,bandaged_limbs=true,Armor=true,Inventory=true,
    zc_equipment=true,zc_equipment_slot=true,zc_equipment_by_hitbox=true
}
local active
function D.WatchSignals()
    if active then return end
    local start=net.Start
    local field,write,dest,send,broadcast,pvs
    local inspect,all,subset
    -- A new Start replaces an unfinished packet, including after Lua errors.
    local function clear()
        if field and net[field]==inspect then net[field]=write end
        if net.Send==subset then net.Send=send end
        if net.SendPVS==all then net.SendPVS=pvs end
        if net.Broadcast==all then net.Broadcast=broadcast end
        dest,field=nil,nil
    end
    subset=function(to)
        local s=dest
        clear()
        local pair=s.pair
        -- Never widen a unicast or the native bare organism recipient list.
        if to and to.GetPlayers then to=to:GetPlayers() end
        local recipients={}
        for _,m in ipairs(pair) do
            local p=m.p
            if IsValid(p) then
                if to==nil or to==p then recipients[#recipients+1]=p
                elseif type(to)=='table' then
                    for _,q in ipairs(to) do if q==p then recipients[#recipients+1]=p;break end end
                end
            end
        end
        if #recipients==0 and net.Abort then return net.Abort() end
        return send(recipients)
    end
    all=function() return subset(nil) end
    inspect=function(value,...)
        -- Restore before WriteTable can recursively write further fields.
        local key,native=field,write
        if net[key]==inspect then net[key]=write end
        field=nil
        if key=='WriteUInt' then
            local room=D.RoomOf(Entity(value))
            if room then
                dest=room
                field='WriteString'
                write=net.WriteString
                net.WriteString=inspect
            end
            return native(value,...)
        elseif key=='WriteString' then
            if not bodyVars[value] then dest=nil end
        elseif key=='WriteVector' then dest=D.RoomAt(value)
        elseif key=='WriteTable' then dest=D.RoomOf(value.owner)
        else dest=D.RoomOf(value) end
        if dest then
            send,broadcast,pvs=net.Send,net.Broadcast,net.SendPVS
            net.Send,net.Broadcast,net.SendPVS=subset,all,all
        end
        return native(value,...)
    end
    local enabled=true
    local function begin(name,...)
        if not enabled then return start(name,...) end
        if dest or field then clear() end
        local result=start(name,...)
        field=fields[name]
        if field then write=net[field];net[field]=inspect end
        return result
    end
    active=function()
        enabled=false
        clear()
        if net.Start==begin then net.Start=start end
    end
    net.Start=begin
end
function D.UnwatchSignals()
    if active then active();active=nil end
end
