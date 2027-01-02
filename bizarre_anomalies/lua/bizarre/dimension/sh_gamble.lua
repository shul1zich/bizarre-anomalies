-- Only public cues and chamber-independent animation constants are shared.
local D=BZ.Dimension
local R={
    weapon='weapon_bz_gamble',base='weapon_revolver2',distance=55,tableZ=37,
    wake=3.45,pitch=17,setDown=.39,
    table=0,take=1,ready=2,spin=3,aim=4,self=5,dry=6,pass=7,live=8,
    double=0,shot=1,turn=2,inward=3,
    duration={[0]=.55,[1]=.82,[2]=0,[3]=1.06,[4]=.22,[5]=.83,[6]=.49,[7]=1.24,[8]=.8}
}
D.RR=R
function R.Ease(n)
    n=math.Clamp(n,0,1)
    return n*n*(3-2*n)
end
function R.ClampView(angle,yaw,opening)
    local diff=(angle.y-yaw+180)%360-180
    if opening then
        angle.p=R.pitch*(1-R.Ease((opening-.14)/.79))
        angle.y=yaw
    else
        angle.p=math.Clamp(angle.p,-32,45)
        angle.y=yaw+math.Clamp(diff,-69,69)
    end
    angle.r=0
    return angle
end

-- One ordered pair of endpoints for WORD WAR. Only accepted words are public.
D.WW={start=0,accepted=1,extended=2,skipped=3,blackout=4,resume=5,timeout=6,
    answer=0,extend=1,skip=2,intermission=2.6,extra=12}
