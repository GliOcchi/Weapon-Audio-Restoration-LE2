public simulated function WARStopFireLoop()
{
    ClearTimer('WARStopFireLoop');
    if (WARLoopEmitter != None)
    {
        WARLoopEmitter.PlaySound(WwiseEvent'Wwise_Weapons_Standard.Play_LE2WAR_SFXWeapon_SMG_Geth_GUN01_player_stop');
        WARLoopEmitter = None;
    }
}
