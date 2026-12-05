public simulated function ForceEndFire()
{
    if (IsTimerActive('WARStopFireLoop'))
    {
        WARStopFireLoop();
    }
    Super.ForceEndFire();
}
