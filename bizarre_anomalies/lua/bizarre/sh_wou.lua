-- WONDER OF U. Timestamps use CurTime, distances use Source units.
BZ.WOUConfig={
    Class='weapon_bz_wou', Omen=5,OmenCD=20,Fate=10,FateCD=40,Boost=1.5,FateMin=45,
    OmenSector=22.5,OmenStick=9,LastGap=5,
    Scan=0.2,Radius=2500,Contact=1.25,Lost=0.35,Aggression=10,Defense=8,Conflict=8,
    AimTime=0.7,ChaseTime=1.5,AimRate=3,ChaseRate=5,Shot=15,Hit=25,Decay=2,Memory=180,Burst=1,
    AimDot=0.998,MoveDot=0.76,LookDot=0.55,Closing=32,MinSpeed=55,HistorySeconds=6,
    MinGap=0.8,RepeatGap=6,CriticalGap=12,Recover=1.5,History=5,Pending=6,Chance=0.8,
    FirstMin=0.25,FirstMax=0.75,FateChance=1,ProjectileLife=5,
    MarkRange=1000,MarkDuration=1000000000,MarkBonus=0,Near=450,Close=120,
    NearRate=2,CloseRate=5,ApproachRate=12,ArmedRate=8,MarkAimRate=15,RateCap=25,
    DrawBonus=20,DrawGap=2,EquipWindow=0.8,
    DefenseGap=1.0,FateBonus=0.10,DefenseCap=0.95,
    DefenseOdds={{100,0.90},{75,0.70},{45,0.50},{20,0.30},{0,0.10}},
    FriendRadius=850,FriendWindow=5,FriendGap=35,FriendActorGap=45,FriendChance=0.85,FriendHistory=20,
    EdictCeiling=7800,MaxPickups=24,TempOwner=7,TempGlobal=16,MaxFlights=12,MaxPaths=64,
    TempLife=4,RoadGlobal=15,RoadGap=25,Horizon=0.85,
    WorldRadius=700,WorldCache=0.65,MaxProps=48,MaxChecks=24,MaxWorldScans=4,SightBudget=96,
    DoorGap=60,AlarmGap=30,AmbientGap=45,WarningChance=0.18,
    Jam=8,Failure=4,Stumble=0.38,Leg=0.65,Steer=0.42,
    -- min score, interval, relative severity weights. Only a loaded HG misfire below 20.
    Bands={
        {min=15,lo=4,hi=7,weights={100,0,0,0}},
        {min=20,lo=4,hi=7,weights={85,15,0,0}},
        {min=45,lo=1.8,hi=3,weights={35,55,10,0}},
        {min=75,lo=1.2,hi=2.2,weights={15,40,40,5}},
        {min=100,lo=0.85,hi=1.5,weights={0,25,55,20}}
    },
    Sounds={
        ambient={'calamity_ambient.wav',0.15}, omen={'calamity_omen.wav',0.17},
        grant={'wonder_of_u_activation.wav',0.34}, sense={'omen_activation.wav',0.32},
        fate={'inevitable_fate.wav',0.4}, misfire={'weapon_misfire.wav',0.55},
        failure={'weapon_failure.wav',0.55}, critical={'calamity_critical.wav',0.17}
    }
}
BZ.WOU=BZ.WOU or {}
function BZ.WOU.SoundPath(id)
    return 'wou/'..BZ.WOUConfig.Sounds[id][1]
end
