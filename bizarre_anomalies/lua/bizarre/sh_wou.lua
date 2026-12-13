-- WONDER OF U. Timestamps use CurTime, distances use Source units.
BZ.WOUConfig={
    Class='weapon_bz_wou', Omen=5,OmenCD=20,Fate=10,FateCD=40,Boost=1.5,FateMin=45,
    OmenSector=22.5,OmenStick=9,LastDuration=12,LastMin=1.5,LastMax=2.5,Window=2,ReadyTimeout=8,
    Scan=0.2,Radius=2500,Lost=0.35,Aggression=10,Conflict=8,
    AimRate=3,ChaseRate=2,Shot=10,Hit=15,Decay=3,Memory=180,
    AimDot=0.998,MoveDot=0.76,LookDot=0.55,Closing=32,MinSpeed=55,HistorySeconds=6,
    MinGap=0.8,RepeatGap=6,CriticalGap=12,Recover=4,History=5,Pending=6,ProjectileLife=5,
    MarkRange=1000,MarkDuration=1000000000,Near=450,
    EquipWindow=1.5,DrawChance=0.2,
    DefenseOdds={{95,0.60},{75,0.45},{45,0.25},{20,0.10},{0,0}},
    FriendRadius=850,FriendWindow=5,FriendGap=35,FriendActorGap=45,FriendChance=0.85,FriendHistory=20,
    EdictCeiling=7800,MaxPickups=24,TempOwner=7,TempGlobal=16,MaxFlights=12,MaxPaths=64,
    TempLife=4,RoadGlobal=15,RoadGap=25,Horizon=0.85,
    WorldRadius=700,WorldCache=0.65,MaxProps=48,MaxChecks=24,MaxWorldScans=4,SightBudget=96,
    DoorGap=15,Jam=8,Failure=4,Stumble=0.38,Leg=0.65,Steer=0.42,
    Bands={
        {min=20,lo=12,hi=18,weights={100,0,0,0}},
        {min=45,lo=7,hi=12,weights={50,35,0,0}},
        {min=75,lo=4,hi=8,weights={50,17,18,0}},
        {min=95,lo=3,hi=6,weights={50,17,18,15}}
    },
    Sounds={
        mark={'calamity_mark.wav',0.5}, sense={'omen.wav',0.5},
        awaken={'calamity_awaken.wav',0.48}, death={'calamity_death.wav',0.5}
    }
}
BZ.WOU=BZ.WOU or {}
function BZ.WOU.SoundPath(id)
    return 'wou/'..BZ.WOUConfig.Sounds[id][1]
end
