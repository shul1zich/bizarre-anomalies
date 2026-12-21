-- Two backends, one trajectory. All distances are in the virtual tunnel.
return function(api)
    local pi,sin,cos,min,max=math.pi,math.sin,math.cos,math.min,math.max
    local deg=180/pi
    local function step(a,b,t)
        local f=min(1,max(0,(t-a)/(b-a)))
        return f*f*(3-2*f)
    end
    local function X(z) return 1.32*sin(z*.30)+.43*sin(z*.54) end
    local function Y(z) return .68*cos(z*.37)+.19*cos(z*.6) end
    local function noise(i)
        local v=sin(i*12.8321)*43758.54
        return v-math.floor(v)
    end
    local irises={'ember','honey','blood','ember','blood'}
    local bands={}
    for i=1,38 do
        local band={}
        for j=1,6 do
            local k=i*17+j
            local z=i+noise(k)*.89
            local a=j*pi/3+i*2.39+noise(k+77)*.51
            local r=2.2+noise(k+9)*1.21
            band[j]={z=z,x=X(z),y=Y(z),u=cos(a)*r,v=sin(a)*r,
                tilt=31*sin(a*2)+noise(k+63)*37-18,
                phase=noise(k+13)*6,rate=1.2+noise(k+20)*1.8,
                w=.85+1.85*noise(k+62)^2,shape=.69+noise(k+16)*.44,iris=irises[1+k%5]}
        end
        bands[i]=band
    end
    local function image(name,x,y,w,h,ang,a)
        if a>.004 and w>0 and h>0 then api.sprite(name,x,y,w,h,ang,min(1,a)) end
    end
    local function eye(x,y,w,angle,open,b,t,alpha,hero,lite,gaze)
        local h=w*.5*b.shape
        image('socket',x,y,w,h,angle,alpha)
        if open<.98 then image('lids',x,y,w,h,angle,alpha*(1-open)) end
        if open<.025 then return end
        local a=alpha*step(0,.29,open)
        local d=w*.28*min(1,b.shape)
        local q=angle/deg
        local cx=x+cos(q)*gaze*w
        local cy=y+sin(q)*gaze*w
        image('sclera',x,y,w,h*open,angle,a*(hero and .94 or .79))
        image(b.iris,cx,cy,d,d*open,angle+open*4+2*sin(t*4+b.phase),a)
        local focus=step(3.39,3.55,t)
        local width=hero and 1.25+.13*sin(t*14)-.99*step(4.14,4.25,t)+.7*step(4.32,4.54,t)
            or .52+.25*sin(t*4+b.phase)-focus*.12
        image('pupil',cx,cy,d*width,d*.97*open,angle,a)
        if hero or not lite and w>150 then
            image('glaze',cx+d*.03*sin(t*7),cy,d,d*open,angle+6*cos(t*5+b.phase),a*.78)
        end
    end
    local function travel(t)
        local v=max(0,t-.18)
        if v<.92 then return 4.7*v*v end
        if t<3.36 then return 3.97808+8.648*(t-1.10)+.49*(t-1.10)^2 end
        local coast=min(t-3.36,.22)
        return 26.024884+10.8628*coast*(1-coast/.44)
    end
    local function tunnel(w,h,t,z,lite,cx,cy)
        local first=max(1,math.floor(z))
        local focus=step(3.32,3.56,t)
        local rot=.55*sin(z*.157)+z*.037
        local f=h*.97
        local camX,camY=X(z),Y(z)
        for i=min(#bands,first+(lite and 8 or 13)),first,-1 do
            if not lite or i%2==1 then
                local band=bands[i]
                local angle=rot+.13*sin(i*8+t*.6)+.012*t
                local c,s=cos(angle),sin(angle)
                for j=1,6 do
                    local b=band[j]
                    local depth=b.z-z
                    if depth>.45 then
                        local scale=f/depth
                        local size=b.w*scale
                        local px=w*.5+(b.u*c-b.v*s+(b.x-camX)*.53)*scale
                        local py=h*.5+(b.u*s+b.v*c+(b.y-camY)*.66)*scale
                        if px>-size*.55 and py>-size*.55 and px<w+size*.55 and py<h+size*.55 then
                            local close=step(3.59+depth*.021,3.77+depth*.021,t)
                            local blink=step(.921,1,sin(b.phase+t*b.rate))*(1-focus)
                            local born=step(.14+b.phase*.066,.65+b.phase*.061,t)
                            local gaze=.042*sin(b.phase*4+t*2.7)*(1-focus)+.049*min(1,max(-1,(w*.5-px)/h))
                            local a=step(.12,.67,t)*step(lite and 9 or 14,2,depth)^1.42*step(4.04,3.86,t)
                            local tilt=b.tilt+15*sin(angle+b.phase)*(1-focus)
                            if not lite and size>96 then
                                image('current',px,py,size*1.63,size*1.63,tilt+t*11,a*.58)
                            end
                            eye(px,py,size,tilt,(1-blink)*(1-close)*born,b,t,a,false,lite,gaze)
                        end
                    end
                end
            end
        end
        image('void',cx,cy,h*.57,h*.53,rot*deg,step(.35,1.3,t)*.83)
    end
    local hero={shape=1,iris='ember',phase=1}
    return function(t,w,h,lite)
        if t<0 or t>=6.5 then return end
        local z=travel(t)
        local flight=step(.33,1.15,t)*step(3.99,3.42,t)
        local cx=w*.5+flight*h*.072*(X(z+8)-X(z))
        local cy=h*.5+flight*h*.09*(Y(z+8)-Y(z))
        local diameter=math.sqrt(w*w+h*h)*1.32
        local tail=step(4.5,6.45,t)
        if t>=4.5 and api.veil and not lite then api.capture() end
        local enter=step(.12,.68,t)*(1-step(4.5,6.15,t))
        if t<.69 then
            if not lite then api.warp(t,w,h,step(.01,.64,t)) end
            image('vessels',cx,cy,w*1.34,h*1.4,0,step(0,.4,t))
            image('maw',cx,cy,diameter,diameter,z*29,step(.07,.55,t))
        end
        local rot=z*4+4*sin(t*3)
        image('chasm',cx,cy,diameter,diameter,rot,enter)
        if not lite then
            local size=diameter*(.93+.052*sin(5*t))
            image('current',cx,cy,size,size,-rot*.61,enter*.58)
        end
        image('void',cx,cy,diameter*1.25,diameter*1.25,0,enter*.51)
        if t<4.04 then tunnel(w,h,t,z,lite,cx,cy) end
        image('void',cx,cy,diameter*2,diameter*2,0,step(3.69,3.99,t)*step(4.42,4.04,t))
        if t>=4 then
            local show=step(4,4.16,t)*(1-step(4.62,6.32,t))
            local size=min(1.76*h,1.24*w)*(.83+.17*step(4,4.48,t)+.012*sin(t*12)*(1-tail)+.09*tail)
            eye(cx,cy,size,0,step(4.03,4.41,t),hero,t,show,true,lite,.008*sin(t*15))
        end
        if t>=4.5 then
            -- Let the iris linger after the socket has thinned away.
            local mist=sin(tail*pi)
            if not lite then
                image('miasma',cx-.1*w*tail,cy-.12*h*tail,w*1.6,h*1.44,tail*24,mist*.39)
                image('vessels',cx,cy,w*(1.4+tail),h*(1.3+tail),-tail*9,mist*.27)
            end
            image('ember',cx,cy,h*.49,h*.49,7+tail*13,mist*.23)
            if api.veil and not lite then api.veil(tail,w,h) end
        end
    end
end
