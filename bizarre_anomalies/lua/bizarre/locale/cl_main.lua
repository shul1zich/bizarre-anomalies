-- Only this module reads language settings. The archived preference is local
-- to the installation and never becomes userinfo or a server preference.
local english=include('bizarre/locale/en.lua')
local dictionaries={en=english,ru=include('bizarre/locale/ru.lua')}
local preference=CreateClientConVar('bz_language','auto',true,false,'BZR: auto / en / ru')
local current,active,groups
local bindings=setmetatable({},{__mode='k'})
local function resolve(manual,game)
    if dictionaries[manual] then return manual end
    return type(game)=='string' and string.lower(game)=='ru' and 'ru' or 'en'
end
function BZ.Language() return current end
function BZ.L(key,...)
    local text=active[key] or english[key] or key
    if select('#',...)==0 then return text end
    return string.format(text,...)
end
-- Stable group references also update open radial panels on a locale change.
function BZ.Words(name) return groups[name] end
function BZ.BindText(panel,setter,key,...)
    local args={...}
    bindings[panel]={setter,key,args}
    panel[setter](panel,BZ.L(key,...))
end
local function updateWeapon(w)
    if not w or not w.BZInstructions then return end
    w.Instructions=BZ.L(w.BZInstructions)
    w.InfoMarkup=nil
end
local function descriptions()
    for _,suffix in ipairs({'erasure','mirror','puppet','rage','schultz','schultz_ii','wou','inverse','dimension','gamble','hitman'}) do
        updateWeapon(weapons.GetStored('weapon_bz_'..suffix))
    end
    -- Existing SWEP instances may hold their own copy of the metadata.
    for _,w in ipairs(ents.FindByClass('weapon_bz_*')) do updateWeapon(w) end
end
local function apply(manual,game)
    local code=resolve(manual,game)
    if current==code then return end
    local old=current
    current=code
    active=dictionaries[code]
    groups=groups or {}
    for key in pairs(english) do
        local group,field=key:match('^([^.]+)%.(.+)$')
        groups[group]=groups[group] or {}
        groups[group][field]=active[key] or english[key]
    end
    if not old then return end
    for panel,b in pairs(bindings) do
        if IsValid(panel) then panel[b[1]](panel,BZ.L(b[2],unpack(b[3]))) end
    end
    descriptions()
    hook.Run('BZRLanguageChanged',code)
end
local function gameLanguage()
    local game=GetConVar('gmod_language')
    return game and game:GetString()
end
function BZ.SetLanguage(code)
    if code~='auto' and not dictionaries[code] then return end
    apply(code,gameLanguage())
    if preference:GetString()~=code then preference:SetString(code) end
end
local id='BZ.Language'
apply(preference:GetString(),gameLanguage())
cvars.AddChangeCallback('bz_language',function(_,_,code) apply(code,gameLanguage()) end,id)
cvars.AddChangeCallback('gmod_language',function(_,_,value) apply(preference:GetString(),value) end,id)
hook.Add('InitPostEntity',id,descriptions)
hook.Add('OnReloaded',id,descriptions)

net.Receive('bz_local_message',function()
    local console=net.ReadBool()
    local key=net.ReadString()
    local args={}
    for i=1,net.ReadUInt(4) do
        local kind=net.ReadUInt(2)
        if kind==1 then args[i]=net.ReadDouble()
        elseif kind==2 then args[i]=BZ.L(net.ReadString())
        else args[i]=net.ReadString() end
    end
    local text=BZ.L(key,unpack(args))
    if console then print(text) else chat.AddText(color_white,text) end
    if key=='admin.denied' then hook.Run('BZRLanguagePanel') end
end)

-- Measure against the actual installed font (including engine fallbacks).
-- Keep the alignment anchor fixed, shrinking only labels that exceed a cell.
function BZ.DrawLabel(limit,text,font,x,y,color,ax,ay,stroke,edge)
    surface.SetFont(font)
    local width=surface.GetTextSize(text)
    if width>limit then
        local m=Matrix()
        local k=limit/width
        m:Translate(Vector(x,y,0)); m:Scale(Vector(k,k,1))
        cam.PushModelMatrix(m,true)
        x,y=0,0
    end
    if stroke then draw.SimpleTextOutlined(text,font,x,y,color,ax,ay,stroke,edge)
    else draw.SimpleText(text,font,x,y,color,ax,ay) end
    if width>limit then cam.PopModelMatrix() end
end
