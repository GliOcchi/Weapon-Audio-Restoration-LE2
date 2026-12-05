public simulated function EndFire(byte FireModeNum)
{
    if (IsTimerActive('WARStopFireLoop'))
    {
        WARStopFireLoop();
    }
    Super.EndFire(FireModeNum);
}
