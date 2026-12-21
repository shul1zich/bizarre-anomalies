-- One recipient, one event. Arguments are data, never format strings.
util.AddNetworkString('bz_local_message')
local function deliver(p,console,key,...)
    if not IsValid(p) or p:IsBot() then return end
    local n=select('#',...)
    net.Start('bz_local_message')
    net.WriteBool(console)
    net.WriteString(key)
    net.WriteUInt(n,4)
    for i=1,n do
        local v=select(i,...)
        if type(v)=='number' then net.WriteUInt(1,2); net.WriteDouble(v)
        elseif type(v)=='table' then net.WriteUInt(2,2); net.WriteString(v.key)
        else net.WriteUInt(0,2); net.WriteString(tostring(v)) end
    end
    net.Send(p)
end
function BZ.Notify(p,key,...) deliver(p,false,key,...) end
local consoleText
function BZ.Console(p,key,...)
    if IsValid(p) then return deliver(p,true,key,...) end
    -- A dedicated server console has no client to render the diagnostic.
    consoleText=consoleText or include('bizarre/locale/en.lua')
    local args={...}
    for i,v in ipairs(args) do
        if type(v)=='table' then args[i]=consoleText[v.key] or v.key end
    end
    print(string.format(consoleText[key] or key,unpack(args)))
end
