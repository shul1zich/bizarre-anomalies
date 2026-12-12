-- WONDER OF U. Timestamps use CurTime, distances use Source units.
BZ.WOUConfig={
    Class='weapon_bz_wou', Omen=5,OmenCD=20,Fate=10,FateCD=40,Boost=1.5,FateMin=45,
    Scan=0.2,Radius=2500,Contact=1.25,Lost=0.35,Aggression=10,Defense=8,Conflict=8,
    AimTime=0.7,ChaseTime=1.5,AimRate=3,ChaseRate=5,Shot=15,Hit=25,Decay=4,Burst=1,
    AimDot=0.998,MoveDot=0.76,LookDot=0.55,Closing=32,MinSpeed=55,HistorySeconds=6,
    MinGap=3,RepeatGap=15,CriticalGap=25,Recover=4,History=5,Pending=6,Chance=0.8,
    FirstMin=1,FirstMax=3,FateChance=1,ProjectileLife=5,
    MarkRange=1000,MarkDuration=30,MarkBonus=25,Near=300,Close=120,
    NearRate=2,CloseRate=5,ApproachRate=8,ArmedRate=5,MarkAimRate=10,RateCap=15,
    DrawBonus=20,DrawGap=2,EquipWindow=0.8,
    WorldRadius=196,WorldCache=0.65,MaxProps=48,MaxChecks=24,MaxWorldScans=4,SightBudget=96,
    DoorGap=60,AlarmGap=30,AmbientGap=45,WarningChance=0.18,
    Jam=1.5,Failure=4,Stumble=0.38,Leg=0.65,Steer=0.42,
    -- min score, interval, relative severity weights. No events below 20.
    Bands={
        {min=20,lo=9,hi=15,weights={85,15,0,0}},
        {min=45,lo=6,hi=10,weights={35,55,10,0}},
        {min=75,lo=4,hi=8,weights={15,40,40,5}},
        {min=100,lo=3,hi=6,weights={5,25,50,20}}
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
