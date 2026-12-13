-- WONDER OF U. Timestamps use CurTime, distances use Source units.
BZ.WOUConfig={
    Class='weapon_bz_wou', Omen=5,OmenCD=20,Fate=10,FateCD=40,Boost=1.5,FateMin=45,
    OmenSector=22.5,OmenStick=9,LastDuration=12,LastMin=1.5,LastMax=2.5,Window=2,ReadyTimeout=8,
    ZoneInner=1200,ZoneOuter=1800,ZoneMargin=80,BreakTime=3,EscapeTime=6,
    Physical={{12,18},{7,12},{4,7},{2.5,4},{1.5,3},{0.6,1}},
    Lanes={{30,30,40},{45,30,25},{55,30,15},{70,20,10},{70,20,10},{85,10,5}},
    LastFlights=18,LastTempGlobal=22,LastTempOwner=10,LastPaths=92,TargetFlights=6,
    FriendScanTime=0.15,FriendReset=0.35,MaxCandidates=6,Retry=0.4,
    Scan=0.2,Radius=2500,Lost=0.35,Aggression=10,Conflict=8,
    AimRate=3,ChaseRate=2,Shot=10,Hit=15,Decay=3,Memory=180,FadeTime=60,
    AimDot=0.998,MoveDot=0.76,LookDot=0.55,Closing=32,MinSpeed=55,HistorySeconds=6,
    MinGap=0.8,RepeatGap=6,CriticalGap=12,Recover=4,History=5,Pending=6,ProjectileLife=5,
    MarkRange=1000,MarkDuration=1000000000,Near=450,
    EquipWindow=1.5,DrawChance=0.2,
    DefenseOdds={{95,0.60},{75,0.45},{45,0.25},{20,0.10},{0,0}},
    FriendRadius=850,FriendWindow=5,FriendGap=35,FriendActorGap=45,FriendSightBudget=48,FriendHistory=20,
    EdictCeiling=7800,MaxPickups=24,TempOwner=7,TempGlobal=16,MaxFlights=12,MaxPaths=64,
    TempLife=4,RoadGlobal=15,RoadGap=25,Horizon=0.85,
    WorldRadius=700,WorldCache=0.65,MaxProps=48,MaxChecks=24,MaxWorldScans=4,SightBudget=96,
    DoorGap=15,Jam=8,Stumble=0.48,Leg=0.85,Steer=0.42,
    Bands={
        {min=20,lo=10,hi=15,weights={100,0,0,0},friend=0},
        {min=45,lo=6,hi=9,weights={45,55,0,0},friend=0.15},
        {min=75,lo=4,hi=6,weights={25,35,40,0},friend=0.40},
        {min=85,lo=2.5,hi=4,weights={15,25,40,20},friend=0.60},
        {min=95,lo=2,hi=3,weights={10,20,45,25},friend=0.75}
    },
    LastWeights={0,10,50,40},
    Sounds={
        grant={'first_grant.wav',0.5},
        mark={'calamity_mark.wav',0.5}, sense={'omen.wav',0.5},
        awaken={'calamity_awaken.wav',0.48}, death={'calamity_death.wav',0.5}
    }
}
BZ.WOU=BZ.WOU or {}
function BZ.WOU.SoundPath(id)
    return 'wou/'..BZ.WOUConfig.Sounds[id][1]
end
