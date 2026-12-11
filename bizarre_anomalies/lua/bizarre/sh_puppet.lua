BZ.PuppetConfig={Class='weapon_bz_puppet',EntryTime=4.5,ArrivalTime=3.0,ObserveTime=60,Possession=45,Knockout=30,Lead=2.0,Intermission=1.5,FinalPause=3,Grace=1.25,MaxDuel=245,BotSkill=0.24,InputRate=0.05,InputTimeout=0.30,ViewRate=0.05,MaxSessions=8}
BZ.Puppet = BZ.Puppet or {}
-- Whitelist only normal body actions, never arbitrary impulses/commands.
BZ.Puppet.MoveMask=bit.bor(IN_FORWARD,IN_BACK,IN_MOVELEFT,IN_MOVERIGHT,IN_DUCK,IN_SPEED,IN_WALK,IN_LEFT,IN_RIGHT)
BZ.Puppet.ActionMask=bit.bor(IN_ATTACK,IN_ATTACK2,IN_RELOAD,IN_USE,IN_JUMP)
BZ.Puppet.AllMask=bit.bor(BZ.Puppet.MoveMask,BZ.Puppet.ActionMask)
