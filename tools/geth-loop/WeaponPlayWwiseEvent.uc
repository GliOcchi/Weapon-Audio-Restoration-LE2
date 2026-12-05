public simulated function WeaponPlayWwiseEvent(WwiseEvent Sound, optional float NoiseLoudness, optional vector SoundLoc)
{
    if (Sound == PlayerFireSound && Sound != None && Instigator != None && Instigator.IsHumanControlled() && !bSuppressAudio)
    {
        if (WARLoopEmitter != None && WARLoopEmitter != Instigator)
        {
            WARStopFireLoop();
        }
        if (WARLoopEmitter == None)
        {
            WARLoopEmitter = Instigator;
            Super.WeaponPlayWwiseEvent(Sound, NoiseLoudness, SoundLoc);
        }
        else if (NoiseLoudness > 0.0)
        {
            Instigator.MakeNoise(NoiseLoudness);
        }
        SetTimer(FMax(MinRefireTime, 0.05) + 0.10, false, 'WARStopFireLoop');
        return;
    }
    Super.WeaponPlayWwiseEvent(Sound, NoiseLoudness, SoundLoc);
}
