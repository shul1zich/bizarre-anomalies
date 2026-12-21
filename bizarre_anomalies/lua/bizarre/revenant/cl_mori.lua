-- Shared presentation for Source and the offline Canvas player.
-- No entity, network, frame-rate or prediction dependencies in this module.
return function(api,C,glyph,cue)
    local M={}
    local min,max,abs,sin,cos,floor=math.min,math.max,math.abs,math.sin,math.cos,math.floor
    local rad=math.pi/180
    local ivory,silver,brass,blood,red,black,white=0xece3ce,0xaaa69b,0xb49a61,0x651421,0xc52b40,0x0b0b0d,0xffffff
    local function sat(v) return max(0,min(1,v)) end
    local function ease(v) v=sat(v); return v*v*(3-2*v) end
    local function fade(t,start,length) return start and 1-ease((t-start)/length) or 0 end
    local function mix(a,b,u) return a+(b-a)*u end
    local function blend(a,b,f)
        local g=1-f
        return floor(floor(a/65536)*g+floor(b/65536)*f+.5)*65536+
            floor((floor(a/256)%256)*g+(floor(b/256)%256)*f+.5)*256+floor((a%256)*g+(b%256)*f+.5)
    end
    local function charged(mask,i) return floor(mask/2^(i-1))%2==1 end
    local function count(d)
        local n=0
        for i=1,5 do if d[i]==1 then n=n+1 end end
        return n
    end
    local s,v,ox,oy,k
    local states={'ACQUIRING','HUNTING','DRAGGING'}
    local function deadline(s,key)
        if key=='souls' and s.shot==0 and (v.count or 0)<5 then return s.manual or 0,C.manual end
        return s.cd[key] or 0,C.cooldown[key]
    end
    local function status(s,key,t,rag,silent)
        if silent then return 'SILENCED' end
        if key=='quick' and rag then return 'RAGDOLL LOCKED' end
        if key=='quick' and s.quick or key=='souls' and s.shot>0
            or key=='scapegoat' and s.cloneEnd>t
            or key=='final' and s.finalEnd>t then return 'ACTIVE' end
        if key=='ricochet' and s.mask~=0 then return 'CHARGED' end
        if key=='abyss' and states[s.phase] then return states[s.phase] end
        if deadline(s,key)>t then return 'COOLDOWN' end
        if key=='souls' and v.count==5 and (s.live<5 or s.mask~=0) then return 'FULL DRUM REQUIRED' end
        if s.live==0 and (key=='quick' or key=='disarm' or key=='ricochet') then return 'EMPTY' end
        return 'READY'
    end

    local function sound(name,volume,t)
        if (v.quiet or -1)>t then return end
        v.quiet=t+(name=='select' and .056 or .105)
        api.sound(name,volume)
    end
    local function spin(t)
        if not v.rotated then return 0 end
        local dt=t-v.rotated
        if dt<.18 then return mix(v.angle,-3,ease((dt-.05)/.13)) end
        return -3*fade(t,v.rotated+.18,.04)
    end
    local function travel(t) return (v.distance or 0)*fade(t,v.select,.15) end
    local function cold(a,t)
        v={select=t-.5,ready={},effects={},quick=a.quick and t-1 or nil}
        if a.dead then v.died=t end
        if a.finalEnd>t then v.final=a.finalEnd-C.silence end
        v.loss={}; v.count=0
        if a.cloneEnd>t then v.copy=a.cloneEnd-C.cloneTime end
        for i=2,#C.order do
            local key=C.order[i]
            if (a.cd[key] or 0)>t then v.ready[key]=a.cd[key] end
        end
    end
    function M.reset() v=nil; s=nil end
    function M.threat(t) if v then v.threat=t end end
    function M.push(t,a,event,shift)
        local old=s
        s=a; s.live=count(s.drum)
        if not old or old.dead~=s.dead then
            local died=v and v.died
            cold(a,t)
            if died then
                v.returned=t
                v.delay=max(0,t-died-C.respawn)
            elseif old and s.dead then
                -- Keep the outgoing drum for the break-up, never present it
                -- as available after the weapon has been removed.
                v.departing=old
            end
            return
        end
        if s.dead then return end
        if s.choice~=old.choice then
            local jump=(s.choice-old.choice+4)%8-4
            v.distance=math.max(-3,math.min(3,travel(t)+jump))
            v.select=t; v.miss=nil
            sound('select',.45,t)
        end
        if shift>0 then
            -- ShiftDrum is authoritative even for an empty chamber. The
            -- muzzle confirmation can arrive in the next reliable packet.
            v.angle=spin(t)+72*shift
            v.rotated=t; v.shot=nil; v.before=old.drum[1]; v.former=6-shift
            v.hot=charged(old.mask,1)
            v.pending=event~=cue.dry and old.drum[1]==1 and a.drum[v.former]==-1
            v.latch=t+.2
            if event==cue.dry then v.dry=t end
        end
        if shift==0 and v.pending and a.drum[v.former]~=-1 then
            v.pending=nil; v.former=nil
        end
        if a.serial~=old.serial then
            v.shot=t
            if v.pending and t-v.rotated<.05 then v.rotated=t; v.latch=t+.2 end
            if not v.pending or t-v.rotated>.22 then v.former=nil end
            v.pending=nil
        end
        if event==cue.miss then v.miss=t end
        if event==cue.seated then
            v.seated=t; v.replaced=old.drum; v.loaded=v.loadID; v.load=nil; v.extract=nil
            v.close=t; v.latch=t+.23; v.guide=0; v.wait=nil
        end
        if s.quick~=old.quick then
            if s.quick then v.quick=t; v.quickOff=nil; sound('eye_open',.4,t)
            else v.quickOff=t; v.quick=nil end
        end
        if a.mask>0 and old.mask==0 then v.wave=t end
        if a.cloneEnd>old.cloneEnd then v.copy=t; v.gone=nil; v.broken=nil end
        if a.cloneEnd==0 and old.cloneEnd>0 then
            v.gone=t; v.broken=event==cue.shatter
        end
        for _,id in ipairs({'left','right'}) do
            if a[id]>=4 and old[id]~=a[id] then v.loss[id]={t=t,kind=a[id]}
            elseif a[id]==1 then v.loss[id]=nil end
        end
        if old.shot==0 and a.shot>0 then
            v.faded=nil; v.finish=nil; v.judge=t; sound('judgement',.65,t)
        elseif old.shot>0 and a.shot==0 then
            v.faded=t; v.spent=max(0,old.shot-1); v.finish=old.shot==6
        end
        if a.finalEnd>old.finalEnd then
            v.final=t; v.shut=nil
            sound('whisper',.38,t)
        elseif old.finalEnd>t and a.finalEnd<=t then
            v.shut=t; v.snap=event==cue.death
        end
        for i=2,#C.order do
            local key=C.order[i]
            if a.cd[key] and a.cd[key]>(old.cd[key] or 0) and a.cd[key]>t then
                v.effects[key]=t
                v.ready[key]=a.cd[key]
            end
        end
    end

    -- Draw coordinates are always in the same 438 x 264 design space.
    local function img(id,x,y,w,h,ang,c,alpha)
        if alpha and alpha<=.003 or w<=0 then return end
        api.sprite(id,ox+x*k,oy+y*k,w*k,(h or w)*k,ang or 0,c or white,sat(alpha or 1))
    end
    local function box(x,y,w,h,c,a)
        if w>0 and a>0 then api.rect(ox+(x-w*.5)*k,oy+(y-h*.5)*k,w*k,max(h*k,1),c,sat(a)) end
    end
    local function text(id,x,y,h,c,a,limit)
        if a<=0 then return end
        if api.caption and api.caption(id,ox+x*k,oy+y*k,h*k,c,sat(a),(limit or 400)*k) then return end
        local g=glyph[id]
        local scale=min(h/g[4],(limit or 400)/g[3])
        local w,hh=(g[3]+16)*scale*k,(g[4]+16)*scale*k
        api.type(g[1],g[2],g[3]+16,g[4]+16,ox+x*k-w*.5,oy+y*k-hh*.5,w,hh,c,sat(a))
    end
    local function num(str,x,y,h,c,a)
        local d=h*.74
        x=x-d*(#str-1)*.5
        for i=1,#str do
            local letter=str:sub(i,i)
            text(letter,x,letter=='.' and y+h*.39 or y,letter=='.' and h*.22 or h,c,a,d*.94)
            x=x+d
        end
    end
    local function secs(dt) return ('%.1f'):format(max(dt,0)) end
    local function ornament(x,y,w,c,a)
        box(x,y,w,1,c,a*.56)
        img('star',x,y,11,15,0,c,a)
        img('scroll',x-w*.5+14,y,34,25,0,c,a)
        img('scroll',x+w*.5-14,y,34,25,180,c,a)
    end
    local function update(t,phase,id)
        if phase and id~=v.loaded and not s.dead then
            if not v.load or id~=v.loadID then
                v.loadID=id; v.extract=nil; v.load=t; v.close=nil; v.wait=nil
            end
            -- WFA exposes its loading guide at .52 and hides it at .80.
            -- It contains no live rounds. A late InsertAmmo cannot refill
            -- any socket until the server actually commits the new drum.
            v.guide=ease((phase-.47)/.05)*(1-ease((phase-.76)/.04))
            if phase>=.375 and not v.extract then v.extract=t end
            v.wait=phase>=1.08 and t+.18 or nil
        elseif v.load and (not v.wait or t>=v.wait) then
            v.load=nil; v.close=t; v.extract=nil; v.guide=0; v.wait=nil
        end
        if v.latch and t>=v.latch then
            if t-v.latch<.17 then sound('latch',.36,t) end
            v.latch=nil
        end
        for key,at in pairs(v.ready) do
            if at<=t then
                if t-at<.3 then
                    v.glint=t; v.finished=key
                    sound('ready',.36,t)
                end
                v.ready[key]=nil
            end
        end
        if v.final and not v.shut and t>=s.finalEnd then v.shut=s.finalEnd; v.snap=false end
        if v.shut and not v.closed then sound('eye_close',.4,t); v.closed=true end
        if not v.shut then v.closed=nil end
        if v.final and not v.shut and not v.opened and t>=v.final+.23 then sound('eye_open',.58,t); v.opened=true end
        if v.shut and t>v.shut+.7 then v.final=nil; v.opened=nil; v.shut=nil end
    end
    local function ghost(t,x,y,angle)
        if not v.copy then return end
        local a=ease((t-v.copy)/.32)*(v.gone and fade(t,v.gone,.5) or 1)
        if a<=0 then return end
        local split=v.broken and ease((t-v.gone)/.5) or 0
        local d=x-19-6*sin((t-v.copy)*1.5)
        img('bezel',d,y-20,204,nil,angle,ivory,a*.6)
        img('ticks',d,y-20,204,nil,angle,ivory,a*.62)
        img('drum',d,y-20,204,nil,spin(t-.08),silver,a*.48)
        if v.broken then
            img('cracks',x,y,204,nil,0,ivory,a)
            for i=1,14 do
                local j=i*2.39
                img('slash',x+cos(j)*(95+split*44),y+sin(j)*(95+split*44),9+i%5,18,j*110+split*110,ivory,a)
            end
        end
    end
    local function eye(x,y,o,pupil)
        if o<=0 then return end
        img('bloom',x,y,94,77,0,red,.58*o)
        img('eye',x,y,62,54*o,0,white,o)
        img('iris',x,y+1,36,35*o,0,white,o)
        img('pupil',x,y+1,15*pupil,21*o,0,white,o)
        img('gleam',x-4,y-4,9,7,0,ivory,.85*o)
    end
    local function center(t,x,y,reload,judge,final,abyss,quick)
        img('boss',x,y,63)
        local highest=max(judge,final,abyss,quick)*(1-reload)
        img('cross',x,y,48*(1-highest*.49),51,0,white,1-highest)
        if reload>.99 then return end
        if judge>0 then
            img('skull',x,y,49,nil,0,white,judge*(1-reload))
        elseif final>0 and s.phase~=3 then
            eye(x,y,final*(1-reload),.75+.39*cos((t-v.final)*3.2))
            img('cracks',x,y,66,nil,0,red,fade(t,v.final,.72))
        elseif abyss>0 then
            if s.phase==3 then
                img('dial',x,y,53,nil,0,white,1-reload)
                img('shadow',x,y,52,nil,0,white,.87*(1-reload))
                num(secs(s.eyeEnd-t),x,y,14,ivory,1-reload)
            else
                img('icon5',x,y,47,nil,0,ivory,abyss*(1-reload))
            end
        elseif quick>0 then
            eye(x,y,quick*(1-reload),1-.88*fade(t,v.threat,.28))
        end
    end
    local function cartridges(t,x,y,r,progress)
        local flash=fade(t,v.shot,.102)
        local lift=v.load and ease((t-v.load)/.38) or 0
        local inlay=fade(t,v.seated,.24)
        local pulse=sin(t*3)*.5+.5
        for i=1,5 do
            local a=(i-1)*72+r
            local dx,dy=sin(a*rad),-cos(a*rad)
            local cx,cy=x+dx*49,y+dy*49
            img('socket',cx,cy,57,nil,a)
            local shown=v.departing or s
            local d=shown.drum[i]
            local hot=charged(shown.mask,i)
            if v.shot and t-v.shot<.04 and i==v.former and v.before==1 and d==-1 then
                d=1; hot=v.hot
            end
            if d~=0 then
                local u=d==-1 and v.extract and sat((t-v.extract)/.44) or 0
                local z=d==-1 and lift or 0
                local w=43+z*4
                local mx=cx+dx*z*3+(i-3)*14*u
                local seated=inlay>0 and v.replaced[i]~=1 and inlay or 0
                local my=cy-z*6+137*u*u-23*u-seated*14
                if u<1 then
                    img(d==-1 and 'spent' or hot and 'charged' or 'brass',mx,my,w*(1-.46*sin(u*math.pi)),w,a+u*345,white,(1-u*u)*(1-.55*seated))
                end
                if d==1 and hot then
                    img('runes',cx,cy,39,nil,a,ivory,.48+.4*pulse)
                    img('bloom',cx,cy,59,nil,0,red,.21+.2*pulse)
                end
                if d==1 and s.live==1 then img('gleam',cx,cy,30,nil,0,ivory,.32+.65*pulse) end
            end
            if progress>0 then
                local n=(i-1+max(0,s.shot-1))%5
                local on=ease((progress*5-n-.83)*6)
                img('bloom',cx,cy,61,nil,0,red,on*.66)
                img('mark',cx,cy,27,nil,0,ivory,on*.9)
            end
            if i==v.former and flash>0 then img('gleam',cx,cy,66,nil,0,ivory,flash) end
        end
    end
    local function watch(t,x,y,f,out)
        local dt=t-(v.died or v.returned)
        local fast=v.died and min(dt,C.respawn) or C.respawn
        local arc=-(fast*315+(v.delay or max(0,dt-C.respawn))*12)
        img('dial',x,y,208,nil,0,white,f)
        img('hour',x,y,92,nil,arc*.37-48,white,f)
        img('minute',x,y,122,nil,arc+7,white,f)
        img('cracks',x,y,183*f,nil,0,silver,f*.88)
        img('rimlight',x,y,203,nil,arc,ivory,f*.85)
        if v.died then
            if f>=1 then v.departing=nil end
            local n=floor(min(dt,C.respawn)*4)
            if n~=v.tick and dt<C.respawn then
                sound('clock',.45,t); v.tick=n
            end
        end
        local a=f*out
        img('patina',x,y+151,355,98,0,white,a*.78)
        text('DEATH HAS NO CLAIM ON ME',x,y+121,11,brass,a,264)
        text('!REINCARNATION',x,y+146,20,ivory,a,282)
        ornament(x,y+163,154,brass,a)
        if s.ends>t then num(secs(s.ends-t),x,y+179,14,ivory,a)
        else text('RETURNING',x,y+179,11,silver,a) end
    end
    local function mechanism(t,open,judge,final,abyss,quick,progress,life,out)
        local dt=t-(v.shot or -10)
        local recoil=dt>=.02 and fade(t,v.shot,.146) or 0
        local jolt=fade(t,v.dry,.1)+fade(t,v.effects.disarm,.18)+recoil
        local x,y=110+2*jolt,126-4*jolt
        local r=spin(t)
        local drive=v.rotated and sat((t-v.rotated-.02)/.2) or 0
        local ring=quick>0 and 0 or sin(drive*math.pi)*7
        if v.final then
            ring=-(((v.shut or t)-v.final)*21%360)
            if v.shut then ring=((ring+180)%360-180)*final end
        end
        ring=ring-95*life
        local size=208+open*8+life*9
        local dark=(v.departing or s).live==0 and life<.2
        ghost(t,x,y,ring)
        img('shadow',x,y+3,size*1.14,nil,0,white,.84)
        img('crown',x,y-108-life*4,50,45,0,white,.76+.24*life)
        img('bezel',x,y,size,nil,ring,dark and silver or white)
        img('ticks',x,y,size,nil,ring,white,(1-final)+final*sat((s.finalEnd-t)/C.silence))
        local remain=s.phase==3 and sat((s.eyeEnd-t)/C.abyss.pull) or 0
        if remain>0 or final>0 then
            local amount=remain>0 and remain or sat((s.finalEnd-t)/C.silence)
            for i=0,math.ceil(amount*60)-1 do
                local theta=(i*6+ring)*rad
                img('star',x+sin(theta)*size*.426,y-cos(theta)*size*.426,3.8,7.5,i*6+ring,final>0 and red or 0xffd17c,.96)
            end
        end
        if life<.995 then
            local bx,by=x+open*12,y+open*12
            if life>0 then
                -- Fracture the old face as the two mechanisms disengage.
                r=r+life*78
                img('rimlight',x,y,size+12,life*12+size,ring,ivory,4*life*(1-life))
            end
            img('clasp',x-92-open*6,y,30,30,open*57,white,1-life)
            img('shadow',bx,by+3,187,nil,0,white,.86)
            img('drum',bx,by,207,nil,r,dark and 0x949091 or white)
            img('etch',bx,by,207,nil,r,final>0 and red or ivory,.94)
            cartridges(t,bx,by,r,progress)
            if (v.guide or 0)>0 then
                local g=v.guide
                img('loader',bx,by-(1-g)*12,169+12*(1-g),nil,r+9*(1-g),white,g*.94)
            end
            center(t,bx,by,open,judge,final,abyss,quick)
            if life>0 then img('cracks',x,y,180,nil,life*8,ivory,3*life*(1-life)) end
            img('pointer',x,y-85,30+quick*4,34,0,dark and 0xff4053 or white,1-life)
            local wave=fade(t,v.wave,.53)
            if wave>0 then img('rimlight',x,y,208,nil,360*(1-wave),red,wave) end
            if open>0 then img('clasp',x+88,y-19,25,27,180-open*60,white,open) end
            local glint=max(fade(t,v.seated,.53),fade(t,v.glint,.39),fade(t,v.returned,.6))
            img('rimlight',x,y,size,nil,120-220*glint,white,glint)
            img('gleam',x-65+142*(1-glint),y-66,66,34,-25,white,glint)
            if final>0 then img('rimlight',x,y,size,nil,ring*2,red,final) end
        end
        if life>0 then watch(t,x,y,life,out) end
    end
    local marks={{25,47},{75,47},{42,78},{58,78},{50,13}}
    local function verdict(t,progress,judge)
        local alpha=s.shot>0 and 1 or fade(t,v.faded,v.finish and .64 or .32)
        if alpha<=0 then return end
        local x,y=106,-79
        local gone=1-alpha
        local crossed=s.shot>0 and max(0,s.shot-1) or v.spent
        img('shadow',x,y,180,185,0,white,.76*alpha)
        img('anatomy',x,y,158,nil,0,ivory,alpha)
        for i=1,5 do
            local q=marks[i]
            local ax,ay=x+(q[1]-50)*1.58,y+(q[2]-50)*1.58
            local lit=progress*5>=i
            img('mark',ax,ay,23,nil,0,lit and 0xff4356 or brass,alpha)
            if i<=crossed then
                img('slash',ax,ay,25,nil,0,red,alpha)
                img('slash',ax,ay,25,nil,90,red,alpha)
            end
        end
        if judge>0 then
            img('bloom',x+136,y-14,125,nil,0,blood,alpha)
            img('skull',x+136,y-14,64,nil,0,ivory,alpha)
            text('!JUDGEMENT',x+136,y+32,15,ivory,alpha,147)
        end
        if v.finish and s.shot==0 then
            for i=1,22 do
                img('star',x+sin(i*4.9)*(23+gone*74),y+cos(i*3.1)*61-gone*(21+i*3),5,7,360*gone+i*10,
                    i%2==0 and silver or brass,alpha)
            end
        end
    end
    local function special(t,key,x,y,a)
        if key=='pipe' then
            local f=fade(t,v.effects.pipe,.64)
            local flight=(1-f)*f*4
            local n=3*(1-sat(((s.cd.pipe or 0)-t)/C.cooldown.pipe))
            for i=-1,1 do
                local dx=x+i*(16+flight*27)
                local dy=y-flight*(10-abs(i)*7)
                if f>0 then img('smoke',dx,dy+7,36,45,i*33,ivory,f*.85) end
                img('tube',dx,dy,27,nil,i*(15+flight*27),ivory,a*(.18+.82*max(f,sat(n-i-1))))
            end
        else
            img('icon'..s.choice,x,y,27,27,0,brass,a)
        end
    end
    local function selector(t,key,rag,silent,a,dim,final)
        if a<.01 then return end
        local x=324
        local dy=travel(t)
        local due,length=deadline(s,key)
        local cd=max(0,due-t)
        local statusName=status(s,key,t,rag,silent)
        if not silent then
            if fade(t,v.miss,.8)>0 then statusName='NO TARGET'
            elseif v.load then statusName='RELOADING' end
        end
        local motion=abs(dy-floor(dy+.5))
        local rest=1-ease((motion-.025)/.16)
        local title=final>0 and key=='final' and fade(t,v.final,1.42) or 0
        local ghost=a*dim
        img('patina',x-11,126,287,156,0,white,a*.88)
        img('patina',x-29,52,244,76,0,white,.67*ghost)
        img('patina',x-26,187,209,46,0,white,.54*ghost)
        text('THE REVENANT',x-34,28,12,ivory,ghost,162)
        ornament(x-34,43,173,brass,ghost)
        -- Circular distance to each slot keeps rapid wheel reversals continuous.
        for i=1,8 do
            local d=(i-s.choice+dy+4)%8-4
            local f=abs(d)
            if f<1.18 then
                local hot=1-ease(f)
                local name=C.names[C.order[i]]
                local y=122+d*61
                local c=blend(silver,ivory,hot)
                local opacity=(1-ease((f-1)/.18))*a*mix(.83*dim,1,hot)
                local px=x-32*f*f
                if f>.5 then
                    text(name,px,y,11+5*hot,c,opacity,175)
                else
                    text('!'..name,px,y,11+10*hot+title,ivory,opacity,208)
                end
            end
        end
        local moving=1-fade(t,v.select,.15)
        local swing=sin(moving*math.pi)*(v.distance or 0)
        img('pointer',209-abs(swing)*2,123-swing*9,17,18,-90-8*swing,brass,a)
        a=a*rest*ease((t-v.select)/.085)
        if a<.01 then return end
        special(t,key,x,91,a)
        local ratio=cd>0 and sat(1-cd/max(.01,length)) or 1
        box(x,143,156,2,black,a)
        box(x,143,156,1,silver,.44*a)
        box(x-78+78*ratio,143,156*ratio,1,cd>0 and red or brass,a)
        img('star',x-78+156*ratio,143,9,13,0,cd>0 and red or ivory,a)
        local badge=statusName=='FULL DRUM REQUIRED' or statusName=='SILENCED' or statusName=='NO TARGET' or statusName=='EMPTY'
        text(statusName,x-(cd>0 and 24 or 0),157,11,badge and 0xff7882 or statusName=='READY' and 0xf3da9f or ivory,a,cd>0 and 110 or 160)
        if cd>0 then num(secs(cd)..'s',x+50,157,12,ivory,a) end
        if v.finished==key then
            local f=fade(t,v.glint,.39)
            img('gleam',x-78+156*(1-f),143,65,21,0,ivory,f)
        end
        if title>0 then img('gleam',x,116,246,94,0,blood,title*a*.62) end
    end
    local function row(icon,tint,seconds,y,a)
        img('patina',298,y,175,27,0,white,.68*a)
        img(icon,241,y,22,nil,0,tint,a)
        num(secs(seconds)..'s',283,y,12,ivory,a)
        return y+23
    end
    local function strip(t,a)
        img('patina',110,245,189,42,0,white,a*.79)
        num('0'..s.live,53,245,17,s.live>0 and ivory or 0xff7274,a)
        text('/',73,246,13,brass,a)
        num('05',89,246,12,silver,a)
        img('star',111,245,9,14,0,brass,a)
        text(s.live==0 and 'EMPTY' or 'REQUIEM',152,245,11,s.live==0 and 0xff7981 or brass,a,68)
        local y=219
        if s.finalEnd>t then y=row('icon7',0xf65067,s.finalEnd-t,y,a) end
        if s.phase>1 and s.eyeEnd>t then y=row('icon5',0xe8a68b,s.eyeEnd-t,y,a) end
        if s.cloneEnd>t then
            y=row(s.aim==0 and 'icon4' or 'duel',s.aim==2 and red or ivory,s.cloneEnd-t,y,a)
            num(tostring(s.hp),331,y-23,11,ivory,a)
            text('HP',358,y-23,9,brass,a)
        end
        if s.quick then
            img('icon1',393,219,24,nil,0,ivory,a)
        end
    end
    local function aim(t,a)
        if s.aim>0 and s.cloneEnd>t then
            img('shadow',41,59,48,nil,0,white,.94*a)
            img('duel',41,59,39,nil,0,s.aim==2 and 0xfa4053 or ivory,a)
        end
    end
    local ids={'left','right'}
    local function lids(x,y,r,f,squeeze,a)
        local rise=r*.014*f
        local h=r*(.06+.44*f)
        for sign=-1,1,2 do
            local angle=sign==1 and 180 or 0
            img('arc',x,y+(rise+2)*sign,r+4,h,angle,black,a)
            img('arc',x,y+rise*sign,r,h,angle,0xffbd8a,a)
            img('arc',x,y+rise*sign,r,h,angle,0xffa66f,a*.55)
        end
        img('slit',x,y,r*.25*squeeze+3,r*.35*f+3,0,blood,f*a)
        img('slit',x,y,r*.25*squeeze,r*.35*f,0,white,f*a)
    end
    local function eyes(t,a,judge)
        for i,id in ipairs(ids) do
            local x,y=110+(i==1 and -56 or 56),-15
            if judge>0 then x=x+205; y=24 end
            local mode=s[id]
            local lost=v.loss[id]
            if mode>0 and mode<4 then
                local o=mode==1 and ease(1-(s.eyeEnd-t)/C.abyss.lock) or 1
                img('shadow',x,y,83,52,0,white,a)
                img('bloom',x,y,82,52,0,mode==3 and red or blood,a*(.36+.14*sin(t*6+i)))
                lids(x,y,66,o,mode==2 and .53 or .98,a)
                if mode==3 then img('gleam',x-4,y-5,16,nil,0,ivory,a) end
            elseif lost then
                local f=fade(t,lost.t,.61)
                if f>0 then
                    local col=lost.kind==5 and red or silver
                    lids(x,y,66,fade(t,lost.t,.19),1,f*a)
                    if lost.kind==5 then img('slash',x,y,52,nil,0,red,a*f) end
                    for j=1,16 do
                        img('star',x+sin(j*3.6)*(22+18*(1-f)),y-(1-f)*(8+j*2),3.7,5,j+t*234,col,a*f)
                    end
                else v.loss[id]=nil end
            end
        end
    end
    function M.seals(t,n,pulse)
        if not v then return end
        v.blank=n==6; v.count=v.blank and 0 or n
        if pulse>0 then
            v.struck=t; v.pulse=pulse
            api.sound('latch',.29)
        end
    end
    local function reticle(t,width,height)
        local pulse=fade(t,v.struck,.66)
        if s.phase~=1 and not v.blank and v.count==0 and pulse==0 then return end
        ox,oy=width*.5,height*.5
        if s.phase==1 then
            local f=ease(1-(s.eyeEnd-t)/C.abyss.lock)
            lids(0,0,99,f,1.2-.84*f,.82)
        end
        if not v.blank and v.count==0 and pulse==0 then return end
        local n=v.count>0 and v.count or pulse>0 and v.pulse or 0
        local a=(v.blank or v.count>0) and 1 or pulse
        local ready=n==5 and pulse or 0
        for i=1,5 do
            local x,y=(i-3)*23,67-1.6*(i-3)^2
            local glow=i==v.pulse and pulse or 0
            local h=22+glow*10
            img('shadow',x,y,35,nil,0,white,.75*a)
            img('bloom',x,y,48,nil,0,red,(glow+.25*ready)*a)
            img('seal',x,y,h,nil,glow*90,i<=n and (n==5 and 0xffcf78 or ivory) or silver,(i<=n and 1 or .35)*a)
            if i<=n then img('slit',x,y,7,10,0,red,a) end
        end
        if ready>0 then
            img('gleam',-60+120*(1-ready),63,75,31,0,ivory,ready)
            text('!JUDGEMENT',0,91,12,ivory,ready,120)
        end
    end
    function M.draw(t,width,height,scale,left,top,rag,silent,phase,stamp,chatY,chatX,chatRight)
        if not s then return end
        update(t,phase,stamp)
        local open=v.load and ease((t-v.load)/.26) or fade(t,v.close,.26)
        local life=s.dead and ease((t-v.died)/.58) or fade(t,v.returned,.62)
        local visible=1-ease(life*1.7)
        local standard=min(width/1920,height/1080)
        local size=min(max(standard,.59)*scale,width/500,height/540)
        local x=max(4,min(width-size*442-4,width*left))
        if chatY and x<chatRight and x+size*438>chatX and chatY>height*.4 then
            v.chat=chatY
            v.hideChat=nil
        elseif v.chat and not v.hideChat then v.hideChat=t end
        if v.chat then
            local amount=v.hideChat and fade(t,v.hideChat,.26) or 1
            size=mix(size,min(size,(v.chat-6)/465),amount)
            top=mix(top,min(top,(v.chat-6-size*164)/height),amount)
            if amount==0 then v.chat=nil end
        end
        local y=max(size*169,min(height-size*294,height*top-size*126))
        k=mix(size,min(height/540,width/560),life)
        ox=mix(x,width*.5-110*k,life)
        oy=mix(y,height*.46-126*k,life)
        local final=v.final and ease((t-v.final)/.4)*(v.shut and fade(t,v.shut,v.snap and .105 or .55) or 1) or 0
        local abyss=s.phase>0 and 1 or 0
        local quick=v.quick and ease((t-v.quick)/.22) or fade(t,v.quickOff,.27)
        local judge=s.shot>0 and 1 or v.judge and fade(t,v.faded,.4) or 0
        local progress=s.shot>0 and 1 or 0
        local dim=(1-.48*open)*(1-.68*fade(t,v.final,1.35))
        if visible>0 then
            selector(t,C.order[s.choice],rag,silent,visible,dim,final)
            if not s.dead then strip(t,visible) end
        end
        mechanism(t,open,judge,final,abyss,quick,progress,life,s.dead and 1 or life)
        if visible>0 then
            aim(t,visible)
            verdict(t,1,judge)
            eyes(t,visible,judge)
            local cut=fade(t,v.effects.disarm,.76)
            if cut>0 then
                local dist=(1-cut)^2*37
                local solid=fade(t,v.effects.disarm,.14)
                img('shadow',311,-49,84,nil,0,white,cut)
                img('palm',311,-49,70,nil,0,ivory,solid)
                img('palm0',311-dist,-49-dist,70,nil,-dist,ivory,cut*(1-solid))
                img('palm1',311+dist,-49+dist,70,nil,dist,ivory,cut*(1-solid))
                img('slash',311,-49,80,nil,0,red,min(1,cut*2)*(1-solid))
            end
        end
        if not s.dead and not silent then reticle(t,width,height) end
    end
    return M
end
