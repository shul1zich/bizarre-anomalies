-- Shared presentation: game-specific geometry, identical scoring state on client/server.
local G=BZ.NeuralGames
local white,muted,green,gold,red,track,cyan=Color(240,232,224),Color(160,150,155),Color(108,222,158),Color(239,192,113),Color(221,91,104),Color(54,48,59),Color(108,179,232)
G.Colors={white=white,muted=muted,green=green,gold=gold,red=red,track=track,cyan=cyan}
local dark,zoneBg,perfectBg=Color(27,25,34),Color(43,87,63),Color(58,130,86)
local tiers={[0]=muted,[1]=red,[2]=gold,[3]=green}
local labels={[0]='neural.miss',[1]='neural.hit',[2]='neural.good',[3]='neural.perfect'}
local sin,cos,rad=math.sin,math.cos,math.rad
-- Circular sector renderer shared by the neural skill check.
local quad={{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0}}
local function arc(x,y,r,start,span,width,col)
    if span<=0 or width<=0 then return end
    draw.NoTexture(); surface.SetDrawColor(col); local n=math.max(1,math.ceil(span/5)); local rr=r+width
    local a=rad(start-90); local pc,ps=cos(a),sin(a)
    for i=1,n do
        a=rad(start+span*i/n-90); local c,si=cos(a),sin(a)
        quad[1].x,quad[1].y=x+pc*r,y+ps*r
        quad[2].x,quad[2].y=x+pc*rr,y+ps*rr
        quad[3].x,quad[3].y=x+c*rr,y+si*rr
        quad[4].x,quad[4].y=x+c*r,y+si*r
        surface.DrawPoly(quad)
        pc,ps=c,si
    end
end
local function pointer(x,y,r,a,col,s)
    a=rad(a-90); surface.SetDrawColor(col)
    local c,si=cos(a),sin(a); local n=math.max(1,math.floor(1.5*s))
    for i=-n,n do surface.DrawLine(x+c*(r-22*s)-si*i,y+si*(r-22*s)+c*i,x+c*(r+14*s)-si*i,y+si*(r+14*s)+c*i) end
end
local function txt(t,font,x,y,col,align) draw.SimpleText(t,font,x,y,col,align or TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER) end
local function marks(a,x,y,scale)
    for i=1,5 do draw.RoundedBox(3,x+(i-1)*30*scale,y,24*scale,6*scale,tiers[a.outcomes[i]] or (i==a.index and white or track)) end
end
function G.Draw(a,x,y,w,h,scale,font,visualTick)
    local s=a.spec; local k=math.min(G.Steps-1,math.max(0,a.k-1)); local visual=math.min(G.Steps-1,a.k,math.max(0,visualTick or k)); local mid=x+w/2; local small=font..'Small'; local label=font..'Label'; local title=font..'Title'
    if s.kind==1 then
        local r=85*scale; local cx,cy=mid-146*scale,y+108*scale
        arc(cx,cy,r,0,360,3*scale,track)
        if a.index<=5 then
            local zone,angle=G.Orbit(a,visual); local half=s.arc/2; local inner=half*BZ.Config.GreenFraction; local middle=half*BZ.Config.YellowFraction
            arc(cx,cy,r-3*scale,zone-half,half-middle,12*scale,red)
            arc(cx,cy,r-3*scale,zone-middle,middle-inner,12*scale,gold)
            arc(cx,cy,r-3*scale,zone-inner,inner*2,12*scale,green)
            arc(cx,cy,r-3*scale,zone+inner,middle-inner,12*scale,gold)
            arc(cx,cy,r-3*scale,zone+middle,half-middle,12*scale,red)
            arc(cx,cy,r+9*scale,zone-0.8,1.6,3*scale,white); pointer(cx,cy,r,angle,white,scale)
        end
        txt(a.hits..' / 5',title,cx,cy-7*scale,white); txt(a.points..' / 15',small,cx,cy+20*scale,gold)
        local left=mid+4*scale
        BZ.DrawLabel(w/2-12*scale,BZ.L('neural.guide'),small,left,y+39*scale,white,TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
        txt(BZ.L('neural.red'),label,left,y+72*scale,red,TEXT_ALIGN_LEFT)
        txt(BZ.L('neural.yellow'),label,left,y+100*scale,gold,TEXT_ALIGN_LEFT)
        txt(BZ.L('neural.green'),label,left,y+128*scale,green,TEXT_ALIGN_LEFT)
        marks(a,left,y+159*scale,scale)
        txt(a.index>5 and BZ.L('neural.done') or (labels[a.lastGrade] and BZ.L(labels[a.lastGrade]) or BZ.L('neural.watch')),small,mid,y+h-14*scale,tiers[a.lastGrade] or muted)
    else
        local left=x+18*scale; local span=w-36*scale; local cy=y+86*scale; local bh=55*scale
        local target=G.Signal(s,k)
        local center=a.pos; local width=s.width
        local lo=math.max(0,center-width/2); local hi=math.min(1,center+width/2)
        local good=math.abs(a.pos-target)<=width/2
        BZ.DrawLabel(span,BZ.L('neural.hold'),small,mid,y+25*scale,white,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        draw.RoundedBox(5,left,cy,span,bh,dark)
        surface.SetDrawColor(track); for i=0,10 do local xx=left+span*i/10; surface.DrawLine(xx,cy+bh+4*scale,xx,cy+bh+10*scale) end
        draw.RoundedBox(3,left+span*lo,cy+3*scale,span*(hi-lo),bh-6*scale,zoneBg)
        surface.SetDrawColor(green); surface.DrawOutlinedRect(left+span*lo,cy+3*scale,span*(hi-lo),bh-6*scale)
        local mark=left+span*target
        surface.SetDrawColor(good and gold or red); surface.DrawRect(mark-2*scale,cy-7*scale,4*scale,bh+14*scale)
        local liveScore=math.floor(a.score/math.max(1,a.k)*100+0.5)
        txt((good and BZ.L('neural.stable') or BZ.L('neural.outside'))..'  •  '..liveScore..'%',title,mid,y+54*scale,good and green or red)
        txt(a.held and BZ.L('neural.held') or BZ.L('neural.released'),label,mid,y+170*scale,muted)
        draw.RoundedBox(3,left,y+185*scale,span,6*scale,track)
        draw.RoundedBox(3,left,y+185*scale,span*liveScore/100,6*scale,good and green or gold)
        txt(BZ.L('neural.accuracy'),label,mid,y+h-14*scale,muted)
    end
end
