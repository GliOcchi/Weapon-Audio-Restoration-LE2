function Repair-WarWeaponExports($package) {
    $projectile = $package.FindExport('SFXGameContentDLC_Tajfun19.Default__SFXProjectile_GethPrimeCannon')
    if ($projectile) {
        $properties = $projectile.GetProperties()
        $impactIndex = -1
        for ($index = 0; $index -lt $properties.Count; $index++) {
            if ($properties[$index].Name.ToString() -ceq 'ImpactSound') {
                $impactIndex = $index
                break
            }
        }
        $legacyImpact = if ($impactIndex -ge 0) { $properties[$impactIndex] }
        if ($legacyImpact -and $legacyImpact.Value -and $package.GetEntry($legacyImpact.Value).ClassName -eq 'WwiseEvent') {
            $explosionSound = $properties | Where-Object { $_.Name.ToString() -ceq 'ExplosionSound' }
            if (!$explosionSound -or $explosionSound.Value -ne $legacyImpact.Value) {
                throw 'Geth Prime Cannon Wwise explosion reference differs from the invalid legacy ImpactSound'
            }
            # Projectile.ImpactSound expects a SoundCue. SFXProjectile_Explosive
            # posts the Wwise event via its ExplosionSound property.
            $properties.RemoveAt($impactIndex)
            $projectile.WriteProperties($properties)
        }
    }

    $diagnostics = [LegendaryExplorerCore.Diagnostics.PackageDiags]
    if ($diagnostics::GetBadForcedExportLeaves($package).Count) {
        $diagnostics::FixBadForcedExport($package)
        if ($diagnostics::GetBadForcedExportLeaves($package).Count) {
            throw "ForcedExport repair did not converge: $($package.FilePath)"
        }
    }
}
