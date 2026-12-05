public event simulated function Destroyed()
{
    WARStopFireLoop();
    Super.Destroyed();
}
