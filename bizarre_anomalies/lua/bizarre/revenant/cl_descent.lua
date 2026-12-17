-- Perspective projection in a private virtual camera. Both Source and the
-- offline viewer supply the same sprite / screen sampling adapter.
return function(api)
    local pi,sin,cos,min,max=math.pi,math.sin,math.cos,math.min,math.max
    local deg=180/pi
    local function step(a,b,t)
        local f=min(1,max(0,(t-a)/(b-a)))
        return f*f*(3-2*f)
    end
    local function X(z) return 1.48*sin(z*.29)+.32*sin(z*.52) end
    local function Y(z) return .68*cos(z*.37)+.15*cos(z*.6) end
    local rings,broken={},{}
    local function noise(i)
        local x=sin(i*12.8321)*43758.54
        return x-math.floor(x)
    end
    local debris={'feather','shell','shard'}
    for i=1,29 do
        local z=1.19*i
        local p={z=z,x=X(z),y=Y(z)}
        for j=1,9 do
            local k=i*10+j
            local theta=2*pi*j/7+i*2.39+noise(k)*.25
            local r=j<=7 and 2.45+noise(k+8)*.68 or 1.14+noise(k+8)*1.14
            p[j]={x=cos(theta)*r,y=sin(theta)*r,tilt=theta*deg+90,
                phase=noise(k+13)*6,rate=1.2+noise(k+20)*1.8,
                w=j<=7 and 1.23+noise(k+3)*1.42 or .25+noise(k)*.29,
                item=j>7 and debris[1+(k%3)] or nil}
        end
        rings[i]=p
    end
    for i=1,21 do
        local a=2.4*i
        broken[i]={x=cos(a),y=sin(a),z=noise(i)*.97+.16,angle=a*deg}
    end
    local function image(name,x,y,w,h,ang,a)
        if a>.004 and w>0 and h>0 then api.sprite(name,x,y,w,h,ang,min(1,a)) end
    end

    local function eye(x,y,w,angle,open,phase,t,alpha,hero,lite)
        local h=w*.5
        image('socket',x,y,w,h,angle,alpha)
        if open<.98 then image('lids',x,y,w,h,angle,alpha*(1-open)) end
        if open<.025 then return end
        local a=alpha*step(0,.29,open)
        local d=w*.28
        local q=angle/deg
        local gaze=hero and 0 or w*.059*sin(phase*4+t*2.7)
        local cx=x+cos(q)*gaze
        local cy=y+sin(q)*gaze
        image('sclera',x,y,w,h*open,angle,a)
        image('iris',cx,cy,d,d*open,angle+open*4,a)
        local focus=hero and step(4.53,4.27,t) or .5+.5*sin(t*4+phase)
        local width=d*(hero and .76+.35*focus or .49+.41*focus)
        image('pupil',cx,cy,width,d*.93*open,angle,a)
        if hero then
            local visible=a*step(4.02,4.24,t)
            image('glow',cx,cy,d*.62,d*.96,0,visible*.45)
            image('stranger',cx,cy,d*.61,d*.68,0,visible)
            image('rift',cx,cy-d*.19,d*.21,d*.045,0,visible*.98)
        end
        if hero or not lite and w>95 then image('glaze',cx,cy,d,d*open,angle,a*.77) end
    end
    -- Continuous velocity across the launch and the hard braking segment.
    local function travel(t)
        if t<1.3 then return .18*t+3.82*max(0,t-.4)^2 end
        local d=min(2.15,t-1.3)
        local coast=max(0,t-3.45)
        return 3.3282+7.056*d+.63*d*d+1.49*(1-math.exp(-coast*6.55))
    end
    local function tunnel(w,h,t,z,lite,amount,cx,cy)
        local camX,camY=X(z),Y(z)
        local near=max(1,math.floor(z/1.19)+1)
        local far=min(#rings,near+(lite and 6 or 11))
        local close=1-step(3.47,3.75,t)
        local f=h*.94
        for i=far,near,-1 do
            local band=rings[i]
            local depth=band.z-z
            if depth>.45 and (not lite or i%2==1) then
                local scale=f/depth
                local rotation=z*.098+depth*.086+t*.14
                local c,s=cos(rotation),sin(rotation)
                local x=w*.5+(band.x-camX)*scale*.53
                local y=h*.5+(band.y-camY)*scale*.66
                local a=amount*step(lite and 8 or 14,3,depth)
                if i%2==0 and not lite then
                    image('current',x,y,scale*7,scale*7,rotation*deg+depth*23,a*.56)
                end
                for j=1,lite and 7 or 9 do
                    local b=band[j]
                    local size=b.w*scale
                    local px=x+(b.x*c-b.y*s)*scale
                    local py=y+(b.x*s+b.y*c)*scale
                    if px>-size*.52 and py>-size*.52 and px<w+size*.52 and py<h+size*.52 then
                        if b.item then
                            local angle=b.tilt+t*b.rate*68
                            image(b.item,px,py,size*(.21+.79*math.abs(sin(angle*.009))),size,angle,a)
                        else
                            local tilt=sin((b.tilt+rotation*deg)*2/deg)*77
                            local blink=1-step(.937,1,sin(b.phase+t*b.rate))
                            local born=step(.37+b.phase*.073,.83+b.phase*.07,t)
                            eye(px,py,size,tilt*.62,blink*close*born,b.phase,t,a,false,lite)
                        end
                    end
                end
            end
        end
        local farFigure=step(1.05,1.88,t)*step(3.71,3.42,t)*amount
        local size=h*(.13+.14*step(1.18,3.48,t))
        image('glow',cx,cy,size*2.6,size*3,0,farFigure*.69)
        image('stranger',cx,cy,size*.85,size,0,farFigure)
        image('rift',cx,cy-size*.29,size*.28,size*.08,0,farFigure)
    end
    return function(t,w,h,lite)
        if t<0 or t>=5 then return end
        local enter=step(.26,1.21,t)
        local release=step(4.53,4.99,t)
        local world=1-release
        local flight=step(.4,1.28,t)*step(4,3.5,t)
        local z=travel(t)
        local cx=w*.5+flight*h*.072*(X(z+9)-X(z))
        local cy=h*.5+flight*h*.086*(Y(z+9)-Y(z))
        local diameter=math.sqrt(w*w+h*h)*1.35
        local pull=step(.02,.85,t)*step(1.38,1.05,t)+step(4.48,4.58,t)*world
        if pull>.001 and not lite then api.warp(t,w,h,pull) end
        if enter>0 and enter<1 then
            image('maw',cx,cy,diameter*(1.15-enter*.85),diameter*(1.15-enter*.85),z*17,step(.32,.68,t)*step(1,.92,enter))
        end
        local rotation=14*z
        image('chasm',cx,cy,diameter,diameter,rotation*.45,enter*world)
        if not lite then
            local swell=1+.14*sin(2.5*t)
            image('current',cx,cy,diameter*swell,diameter*swell,-rotation*.88,enter*world*.75)
        end
        if t>=.37 and t<3.96 then
            tunnel(w,h,t,z,lite,step(.37,.84,t)*step(3.96,3.59,t),cx,cy)
        end
        if t>=3.58 then
            local present=step(3.58,3.88,t)*step(4.78,4.50,t)
            local size=min(1.55*h,1.18*w)*(.81+.19*step(3.65,4.48,t)+.45*release)
            image('glow',cx,cy,size*1.4,size*.79,0,present*.45)
            eye(cx,cy,size,0,step(3.84,4.19,t),0,t,present,true,lite)
        end
        if t>=4.5 then
            local q=(t-4.5)*2
            local pulse=step(.23,0,q)
            image('rift',cx,cy,diameter*2,diameter,0,pulse*.8)
            image('fault',cx,cy,diameter*(.45+q*.5),diameter*(.45+q*.5),0,step(0,.055,q)*world)
            for i=1,lite and 7 or #broken do
                local b=broken[i]
                local d=h*(.05+q*1.7)*b.z
                local sz=h*(.035+.16*q)*b.z
                image('shard',cx+b.x*d,cy+b.y*d,sz,sz,b.angle+q*211,world)
            end
        end
    end
end
