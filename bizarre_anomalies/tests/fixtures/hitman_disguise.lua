-- Real HITMAN hooks, native wound input when the Z-City checkout is available.
return function(p,v,owner,weapon,event,hit,rx,advance,mul,quiet)
    local H=BZ.Hitman
    local function yes() return true end
    local function no() return false end
    util.IsValidModel=function(m) return m~='error' end
    table.Copy=function(t) local r={};for k,x in pairs(t) do r[k]=x end;return r end
    local function character(e,model,name,id)
        e.model,e.PlayerName,e.skin,e.group,e.tint=model,name,id,id,Vector(id,id,id)
        e.PlayerColor,e.Colthesmain=e.tint,'color'..id
        e.vars.Accessories={hat=id}
        e.material,e.materials,e.color='cloth'..id,{[0]='shirt'..id},id
        function e:GetNWString(k,d) return self[k] or d end
        function e:SetNWString(k,value) self[k]=value end
        e.GetNWVector,e.SetNWVector=e.GetNWString,e.SetNWString
        function e:GetBodyGroups() return {{id=1}} end
        function e:GetBodygroup(i) assert(i==1);return self.group end
        function e:SetBodygroup(i,b) assert(i==1);self.group=b end
        function e:GetMaterials() return {'fabric','head'} end
        function e:GetSubMaterial(i) return self.materials[i] end
        function e:SetSubMaterial(i,value)
            if i then self.materials[i]=value else self.materials={} end
        end
        for key,f in pairs({Model='model',Skin='skin',Material='material',Color='color',PlayerColor='tint'}) do
            local field=f
            e['Get'..key]=function(self) return self[field] end
            e['Set'..key]=function(self,value) self[field]=value end
        end
    end
    character(p,'real','Agent',1)
    local rag={vars={},IsPlayer=no,IsRagdoll=yes,GetNoDraw=no,GetClass=function() return 'prop_ragdoll' end,
        ply=owner,GetNetVar=p.GetNetVar,GetNWEntity=p.GetNWEntity,SetNetVar=p.SetNetVar}
    character(rag,'other','Borrowed',2)
    rag.organism={owner=rag,alive=false}
    owner.hp,owner.RagdollDeath=0,rag
    local target=rag
    hg.eyeTrace=function(actor,reach,ignore)
        assert(actor==p and ignore==p and reach<=96)
        return {Hit=true,Entity=target}
    end
    local org,account,inventory=p.organism,p:UserID(),p.ws
    local function check(copy)
        local id=copy and 2 or 1
        assert(p.PlayerName==(copy and 'Borrowed' or 'Agent') and p.model==(copy and 'other' or 'real'))
        assert(p.skin==id and p.group==id and p.color==id and p.tint.x==id and p.PlayerColor.x==id)
        assert(p.Colthesmain=='color'..id and p.material=='cloth'..id and p.materials[0]=='shirt'..id)
        assert(p.vars.Accessories.hat==id and p.vars.Accessories~=rag.vars.Accessories)
        assert(p.organism==org and p:UserID()==account and p.ws==inventory and p.hp==100)
    end
    assert(H.Apply(p))
    local s=H.owners[p]
    assert(s.w.DontEquipInstantly and p.ws[H.flash].DontEquipInstantly)
    local function mask()
        target=rag
        p.wep=s.w
        event('PlayerSwitchWeapon',p,nil,p.wep)
        assert(H.Disguise(p,p.wep) and s.mode==5 and not H.Toggle(p))
        check(true)
    end
    assert(not H.Disguise(p,s.w))
    p.wep=s.w
    rag.organism.alive=true;assert(not H.Disguise(p,s.w));rag.organism.alive=false
    owner.FakeRagdoll=rag;assert(not H.Disguise(p,s.w));owner.FakeRagdoll=nil
    rag.ply=p;assert(not H.Disguise(p,s.w));rag.ply=owner
    rag.organism=nil;assert(not H.Disguise(p,s.w));rag.organism={owner=rag,alive=false}
    rag.BZPocket=true;assert(not H.Disguise(p,s.w));rag.BZPocket=nil
    target=v;assert(not H.Disguise(p,s.w))
    mask()
    p.model,p.PlayerName='real','Agent'
    event('Player Getup',p)
    check(true)
    p.keys={[IN_DUCK]=true,[IN_FORWARD]=true,[IN_SPEED]=true}
    assert(mul()==1 and not event('HG_PlayerFootstep',p))
    p.StaminaExhaustMul=1
    hg.organism.module.stamina[2](p,org,.1);assert(p.cost==1)
    v.yaw=180;advance(9)
    assert(s.x==100 and mul()==1 and p.hp==100)
    hg.organism.module.pulse[2](p,org,.1)
    assert(p.pulsePain==7 and not org.needotrub)
    rx.bz_hitman_reveal(0,v);check(true)
    rx.bz_hitman_reveal(0,p);check(false)
    assert(s.x==100 and mul()==.6)
    mask();event('PlayerCanLegAttack',p);check(false)
    mask();event('EntityTakeDamage',p,{GetAttacker=function() return v end,GetDamage=function() return 7 end});check(false)
    mask();event('DoPlayerDeath',p);check(false)
    mask();p.muted=true;H.Suppress(p);check(false);s.x=0;p.muted=false;advance(.25)
    s.x=0;v.yaw=0
    local custom=weapon('weapon_custom_test')
    custom.HoldType='knife'
    event('WeaponEquip',custom,p)
    assert(custom.DontEquipInstantly and not H.Knife(custom) and event('PlayerCanPickupWeapon',p,custom)==false)
    custom.IsSpawned=true
    assert(event('PlayerCanPickupWeapon',p,custom)==nil)
    local wfa=p:Give('weapon_ssdagger')
    assert(wfa.DontEquipInstantly and H.Knife(wfa))
    p:DropWeapon(wfa)
    local fresh=weapon('weapon_ssdagger')
    assert(event('PlayerCanPickupWeapon',p,fresh)==false)
    fresh.init,fresh.IsSpawned=true,true
    assert(event('PlayerCanPickupWeapon',p,fresh)==nil)
    fresh.init,fresh.IsSpawned=false,false
    assert(event('PlayerCanPickupWeapon',p,fresh)==nil)
    local z,pack=os.getenv('BZ_ZCITY_FULL_ROOT'),os.getenv('BZ_WFA_ROOT')
    local wfaClasses={ssdagger=true,hg_vilka=true,hg_can=true,tomahawkasspocket=true}
    for _,c in ipairs({'sogknife','buck200knife','pocketknife','melee','ssdagger','bat','hg_axe','hammer',
        'hg_sledgehammer','hg_spear_knife','hg_machete','hg_vilka','tomahawkasspocket','hg_can'}) do
        local w=weapon('weapon_'..c)
        local root
        if wfaClasses[c] then root=pack elseif z then root=z..'/lua' end
        if root then
            local file=assert(io.open(root..'/weapons/'..w:GetClass()..'.lua'))
            local src=file:read('*a')
            file:close()
            w.Base=src:match('SWEP%.Base%s*=%s*"([^"]+)"')
            w.HoldType=src:match('SWEP%.HoldType%s*=%s*"([^"]+)"')
            if c=='melee' then
                assert(src:find('self:SetInAttack(true)',1,true) and src:find('dmginfo:SetInflictor(self)',1,true))
            else assert(w.Base=='weapon_melee',c) end
        else w.Base='weapon_melee' end
        w.ishgweapon=true
        w.IsSpawned=true
        assert(not H.Forbidden(w) and H.Melee(w) and event('PlayerCanPickupWeapon',p,w)==nil,c)
        if c:find('spear') or c=='hg_machete' then assert(not H.Knife(w)) end
    end
    local wounds=0
    v.LookupBone=function(_,name) assert(name=='ValveBiped.Bip01_Neck1');return 2 end
    local native
    if z then
        local f=assert(io.open(z..'/lua/homigrad/organism/tier_1/modules_input/sv_organs.lua'))
        local text=f:read('*a');f:close()
        local src=assert(text:match('(local function isCrush.-\nend)'))..'\nlocal input_list={}\n'..
            assert(text:match('(local function getlocalshit.-input_list%.arteria = function.-\nend)'))..'\nreturn input_list.arteria'
        local env=setmetatable({DMG_BULLET=2,DMG_BUCKSHOT=8,DMG_BLAST=16,isbool=function(x) return type(x)=='boolean' end,
            angZero=Angle(0,0),vecZero=Vector(),WorldToLocal=function(pos,ang) return pos,ang end,
            hg={AddHarmToAttacker=function(_,n) assert(n==15) end},
            string={Replace=function(str,a,b) return (str:gsub(a,b)) end}},{__index=_G})
        src=src:gsub('!=','~='):gsub('//[^\n]*','')
        native=assert(load(src,'HG artery','t',env))()
        function v:GetBonePosition(i) assert(i==2);return self.pos,Angle(0,0) end
    end
    hg.organism.input_list={arteria=function(o,b,n,d,key,dir,actual)
        assert(o==v.organism and b==key and n==2 and actual and d:GetAttacker()==p)
        if native then
            o.arteria,o.painadd,o.arterialwounds=0,0,{}
            native(o,b,n,d,key,dir,actual)
            assert(o.arteria==1 and #v.vars.arterialwounds==1 and v.vars.arterialwounds[1][4]==key)
            o.arteria=0
        end
        wounds=wounds+1
    end}
    local function swing(c)
        local w=p.ws[c] or p:Give(c)
        local function set(self,on) self.active=on end
        w.Base='weapon_melee'
        w.SetInAttack=set
        w.GetInAttack=function(self) return self.active end
        w.GetLastAttack=function(self) return self.stamp end
        w.GetAttackLength=function() return 52 end
        p.wep=w
        event('PlayerSwitchWeapon',p,nil,w)
        target=v
        w.stamp=CurTime()
        w:SetInAttack(true)
        assert(not s.mask and not s.vanish)
        return w,set
    end
    mask()
    local w,set=swing('weapon_ssdagger')
    s.x=22
    assert(hit(v,w)==10 and wounds==1)
    assert(hit(v,w)==10 and wounds==1)
    w:SetInAttack(false);s.x=0
    mask();assert(w.SetInAttack==set)
    w=swing('weapon_sogknife');assert(hit(v,w)==10 and wounds==2)
    mask();s.x=.01;w=swing('weapon_sogknife');assert(hit(v,w)==10 and wounds==2)
    mask();s.x=0;w=swing('weapon_melee');v.pos.x=-48
    assert(hit(v,w)==10 and wounds==2)
    v.pos.x=48;hit(v,w);assert(wounds==2)
    mask();w=swing('weapon_bat');assert(hit(v,w)==10 and wounds==2)
    mask();w=swing('weapon_sogknife');w:SetInAttack(false)
    w:SetInAttack(true);assert(hit(v,w)==20 and wounds==2);w:SetInAttack(false)
    assert(H.Toggle(p))
    w=swing('weapon_buck200knife')
    assert(hit(v,w)==20 and wounds==3)
    mask();w=swing('weapon_sogknife')
    assert(BZ.Damage.Acquire('debt',function() return true end))
    hit(v,w);BZ.Damage.Release('debt');assert(wounds==3)
    mask();H.Remove(p);check(false);quiet()
    assert(H.Apply(p));s=H.owners[p]
    mask();event('PlayerDisconnected',p);check(false);quiet()
    print('HITMAN DISGUISE, Z-City/WFA swings, misses, native wound input enabled='..tostring(native~=nil)..', restoration OK')
end
