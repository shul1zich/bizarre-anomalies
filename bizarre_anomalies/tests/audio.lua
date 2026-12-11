-- Mock the asynchronous GMod audio channel and network effects.
BZ={}; local requests,receivers,sounds,hooks={},{},{},{}
local now=0; local cue,subject,started
function CurTime() return now end
function IsValid(v) return type(v)=='table' and not v.invalid end
function Color(r,g,b) return {r=r,g=g,b=b} end
GMOD_CHANNEL_PLAYING=1
sound={PlayFile=function(path,flags,callback) requests[#requests+1]={path=path,flags=flags,callback=callback} end}
net={Receive=function(n,f) receivers[n]=f end,ReadUInt=function() return cue end,ReadEntity=function() return subject end,ReadFloat=function() return started end}
surface={PlaySound=function(path) sounds[#sounds+1]=path end}
hook={Add=function(e,id,f) hooks[id]=f end,Remove=function(e,id) hooks[id]=nil end}
local halos={}; halo={Add=function(ents,color,x,y,passes,additive,ignoreZ) assert(not ignoreZ and passes==1); halos[#halos+1]={ents=ents,color=color} end}
BZ.Body=function(p) return p end
dofile('lua/bizarre/cl_audio_beats.lua'); dofile('lua/bizarre/cl_audio.lua')
local A=BZ.Audio; local function ch()
 local c={time=0}; function c:Stop() self.stopped=true end; function c:Play() self.playing=true end
 function c:SetVolume(v) self.volume=v end; function c:EnableLooping(v) self.loop=v end
 function c:GetState() return self.playing and not self.stopped and GMOD_CHANNEL_PLAYING or 0 end; function c:GetTime() return self.time end; return c
end
local function fire(v) cue=v; receivers.bz_audio_cue() end
assert(#requests==0 and not next(hooks)); fire(1); assert(requests[1].path:match('clock%.mp3$')); fire(2); local delayed=ch(); requests[1].callback(delayed); assert(delayed.stopped and not delayed.playing)
fire(1); local debt=ch(); requests[2].callback(debt); assert(debt.playing and not debt.loop); fire(3); assert(debt.stopped and sounds[#sounds]:match('transfer%.wav$')); fire(4); fire(0); assert(sounds[#sounds]:match('ready%.wav$')); fire(5); assert(sounds[#sounds]:match('arrival%.wav$'))
A.Play('rage','rage/charge.mp3',.33,true); local charge=ch(); A.Volume('rage',.45); requests[3].callback(charge); assert(charge.loop and charge.volume==.45); A.Volume('rage',.6); assert(charge.volume==.6)
A.Play('rage','rage/overdrive.mp3',.4,true); assert(charge.stopped); local over=ch(); requests[4].callback(over); assert(over.loop)
over.time=BZ.RageBeats[1]; assert(A.RageBeat()>.99); over.time=over.time+.10; assert(A.RageBeat()<.2); over.time=over.time+.10; assert(A.RageBeat()==0); over.time=BZ.RageBeats[#BZ.RageBeats]; assert(A.RageBeat()>.99); over.time=0; assert(A.RageBeat()==0); A.Stop('rage'); assert(over.stopped and A.RageBeat()==0)
subject={Alive=function() return true end,GetNWEntity=function() return {} end}; started=10; now=10; receivers.bz_mirror_arrival(); local pulse=hooks['BZ.Mirror.Arrival']; assert(pulse); now=10.475; pulse(); local peak=halos[#halos].color.b; now=10.85; pulse(); assert(halos[#halos].color.b<peak); now=12.62; pulse(); assert(not next(hooks))
print('Audio: stop-before-load, debt transfer/ready cues, music switch/loop clock, beat envelope, mirror peak and cleanup OK')

-- Mirror sound goes privately to both partners, not PVS observers.
local sent={}; local packet; local writer
resource={AddFile=function() end}; util={AddNetworkString=function() end}
RecipientFilter=function() return {AddPVS=function() end,AddPlayer=function() end} end
net.Start=function(name) packet=name end; net.WriteUInt=function(id) writer=id end; net.WriteEntity=function() end; net.WriteFloat=function() end
net.Send=function(who) sent[#sent+1]={packet,who,writer} end
local p,q={IsBot=function() return false end},{IsBot=function() return false end,GetPos=function() return {} end}
dofile('lua/bizarre/sv_audio.lua'); BZ.MirrorArrival(p,q)
assert(#sent==3 and sent[1][1]=='bz_mirror_arrival' and sent[2][1]=='bz_audio_cue' and sent[2][2]==p and sent[2][3]==5 and sent[3][2]==q and sent[3][3]==5)
print('Mirror private audio server routing OK')
