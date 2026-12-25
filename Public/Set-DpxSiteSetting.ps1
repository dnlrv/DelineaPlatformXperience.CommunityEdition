###########
#region ### Set-DpxSiteSetting # CMDLETDESCRIPTION : Sets one workload setting on an Engine Management Site :
###########
function Set-DpxSiteSetting
{
    <#
    .SYNOPSIS
    Set one workload setting on an existing Site on the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to set a single setting on a Site on a connected Delinea Platform instance - the per-workload configuration values that the Platform's Site settings page shows (for example the Audit Collector port, the AD Rapid Discovery sync interval, or the Command Relay permissions check). It requires an existing, valid $DPXCEConnection to exist.

    This cmdlet updates the Site through the documented engine-pool/api/Sites endpoint (PUT), the Platform's single save operation for Sites. It always re-fetches the Site from the Platform before saving - the Platform rewrites a Site's settings map and stamp itself in the background, so a snapshot from Get-DpxSite can already be stale - then changes exactly one entry in the settings map (the setting with -Key inside the workload bucket with -WorkloadId) and saves the whole Site, leaving every other setting untouched.

    A Site's settings map is keyed by workload id. Pass -WorkloadId to target one workload's settings, or omit it to target the Site-level defaults bucket (the all-zero workload id 00000000-0000-0000-0000-000000000000), which holds a Site's infrastructure defaults.

    The setting-template catalog (see Get-DpxSiteSettingTemplate) is used to resolve human-readable names for the confirmation prompt and to guard secret references - a setting whose template marks it as a 'secretpicker' (for example a Collector or Command Relay service account) is rejected, because the Platform stores those values as managed secret references, not plaintext, and this cmdlet does not write secrets. The catalog never gates which keys may be set: some settings the Platform and its GUI manage - for example the proxy keys such as D_IWA_PORT or D_JIT_PROXY_HTTPS_PORT - have no catalog entry, and they remain settable.

    The save is confirmed before it runs (SupportsShouldProcess), so under -WhatIf the cmdlet fetches the current Site (a read changes nothing) and shows what would be saved without calling the update endpoint. On success the saved Site is returned as a DpxSite object (PSTypeName 'Delinea.Platform.EngineManagement.Site').

    .INPUTS
    DpxSite
    You can pipe a DpxSite object from Get-DpxSite to this cmdlet; its Id selects the Site to update and must be present.

    .OUTPUTS
    `DpxSite`
    This cmdlet outputs one DpxSite object describing the saved Site.

    .EXAMPLE
    ```powershell
    Get-DpxSite -Name "LalalaSite" | Set-DpxSiteSetting -Key D_C_PORT -Value 6000
    ```
    This will set the Site-level defaults bucket of LalalaSite (the all-zero workload id, used when -WorkloadId is omitted) to hold Collector Port 6000 as the Site's default, and save the Site. Pass -WorkloadId to target one workload's settings instead.

    .EXAMPLE
    ```powershell
    Get-DpxSite -Name "LalalaSite" | Set-DpxSiteSetting -WorkloadId 87c4eafb-acd0-4026-8078-ae10b1301b6b -Key D_EM_SYNC_INTERVAL -Value 10
    ```
    This will set the AD Rapid Discovery sync interval on LalalaSite to 10 minutes and save the Site, leaving every other setting untouched.

    .EXAMPLE
    ```powershell
    Get-DpxSite -Name "LalalaSite" | Set-DpxSiteSetting -Key D_C_PORT -Value 6000 -WhatIf
    ```
    This will fetch the current Site and show what the update would do without calling the API, since the cmdlet supports ShouldProcess.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-24
    - Version: 1.3.5
    - Prerequisites: An active $DPXCEConnection
    - Permissions: Depends on the target endpoint.

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium', DefaultParameterSetName = 'ByObject')]
    param
    (
        # The Site to update, usually piped from Get-DpxSite; its Id selects the Site (ByObject set).
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, Position = 0, ParameterSetName = 'ByObject')]
        [DpxSite]$Site,

        # The id of the Site to update (ById set).
        [Parameter(Mandatory = $true, Position = 0, ParameterSetName = 'ById')]
        [Alias('Id')]
        [System.String]$SiteId,

        # The workload whose settings to edit. Omit to target the Site-level defaults bucket
        # (00000000-0000-0000-0000-000000000000), which holds the Site's infrastructure defaults.
        [Parameter(Mandatory = $false, ParameterSetName = 'ByObject')]
        [Parameter(Mandatory = $false, ParameterSetName = 'ById')]
        [System.String]$WorkloadId,

        # The setting key to set, e.g. D_EM_SYNC_INTERVAL or D_IWA_PROXY_ENABLED.
        [Parameter(Mandatory = $true, ParameterSetName = 'ByObject')]
        [Parameter(Mandatory = $true, ParameterSetName = 'ById')]
        [System.String]$Key,

        # The value to store for the setting, as the string the Site's settings map holds.
        [Parameter(Mandatory = $true, ParameterSetName = 'ByObject')]
        [Parameter(Mandatory = $true, ParameterSetName = 'ById')]
        [System.String]$Value
    )

    process
    {
        Write-Verbose ("Set-DpxSiteSetting invoked. Parameter set [{0}]. SiteId=[{1}] WorkloadId=[{2}] Key=[{3}]." -f $PSCmdlet.ParameterSetName, $SiteId, $WorkloadId, $Key)

        # Resolve the target Site id. The piped Site must carry an Id - a Site without one
        # cannot be updated, and a hollow piped object must not turn into a garbage lookup.
        if ($PSCmdlet.ParameterSetName -eq 'ByObject')
        {
            if ([System.String]::IsNullOrEmpty($Site.Id))
            {
                throw "Set-DpxSiteSetting requires a Site with an Id to update. The piped Site has none - use Get-DpxSite to fetch a real Site first."
            }# if the piped Site is not tied to an existing entity

            $SiteId = $Site.Id
        }# ByObject

        # Resolve the target workload bucket. The outer settings map is keyed by workload id;
        # an omitted WorkloadId targets the Site-level defaults bucket (the all-zero id).
        $targetWorkload = $WorkloadId
        if ([System.String]::IsNullOrEmpty($targetWorkload))
        {
            $targetWorkload = '00000000-0000-0000-0000-000000000000'
        }# if no workload was supplied

        # Both parameter sets merge onto a FRESH read (see Read-DpxSiteFresh). This read is
        # allowed before the ShouldProcess gate: a GET changes nothing, and the preview needs
        # the current state.
        $dto = Read-DpxSiteFresh -SiteId $SiteId

        # surface an API error object instead of treating it as a Site to merge
        if ($dto -is [DPXCEException])
        {
            return $dto
        }# if the fetch returned an error envelope

        # a null result means the tenant returned nothing; there is nothing to merge
        if ($null -eq $dto)
        {
            return
        }# if the fetch returned nothing

        # Convert the settings map to a mutable nested hashtable (null becomes an empty map),
        # and make sure the target workload bucket exists before setting into it.
        $settings = ConvertTo-DpxHashtable $dto.settings
        if (-not $settings.ContainsKey($targetWorkload))
        {
            $settings[$targetWorkload] = @{}
        }# if the workload bucket does not exist yet
        $bucket = $settings[$targetWorkload]
        if ($bucket -isnot [System.Collections.IDictionary])
        {
            $settings[$targetWorkload] = @{}
            $bucket = $settings[$targetWorkload]
        }# if the existing bucket is not a map (defensive; replace it)

        # Resolve human-readable labels from the setting-template catalog, and reject secret
        # references. The catalog is advisory only - raw keys (for example the proxy keys) have
        # no template entry and remain settable. A missing or erroring catalog never blocks the
        # set; it only means the prompt shows raw ids instead of display names.
        $settingLabel = $Key
        $workloadLabel = $targetWorkload
        $templates = Get-DpxSiteSettingTemplate -SiteId $SiteId
        if (($templates -isnot [DPXCEException]) -and ($null -ne $templates))
        {
            foreach ($wt in @($templates))
            {
                if ($wt.WorkloadId -eq $targetWorkload)
                {
                    if (-not [System.String]::IsNullOrEmpty($wt.WorkloadDisplayName))
                    {
                        $workloadLabel = $wt.WorkloadDisplayName
                    }# if the workload has a display name

                    foreach ($st in @($wt.SettingTemplates))
                    {
                        if ($st.Key -eq $Key)
                        {
                            if (-not [System.String]::IsNullOrEmpty($st.Name))
                            {
                                $settingLabel = $st.Name
                            }# if the setting has a display name

                            # the Platform stores service-account values as managed secret
                            # references, not plaintext; the GUI shows them read-only, so the
                            # cmdlet refuses to write them (scope decision, 2026-12-24).
                            if ($st.ValueType -eq 'secretpicker')
                            {
                                throw ("Set-DpxSiteSetting does not write secrets: setting [{0}] on workload [{1}] is a secret reference (ValueType 'secretpicker'). Manage it through the Platform's service-account pickers." -f $Key, $workloadLabel)
                            }# if the setting is a secret reference
                        }# if this template is the targeted key
                    }# foreach setting template
                }# if this workload view is the target
            }# foreach workload template view
        }# if the catalog is usable

        # Apply the change: exactly one entry in one bucket.
        $bucket[$Key] = $Value

        # confirm before calling the update endpoint. Under -WhatIf ShouldProcess returns false
        # here, so the write never fires; the read-only fetches already ran because the preview
        # needs the current state (and GETs change nothing).
        if (-not $PSCmdlet.ShouldProcess($dto.name, ("Set setting {0} on workload {1} ({2})" -f $settingLabel, $workloadLabel, $targetWorkload)))
        {
            return
        }# if the user declined the ShouldProcess prompt / running under -WhatIf

        # Save-DpxSite owns the PUT seam and wrapper; the scalars fall back to the fresh DTO.
        return (Save-DpxSite -Dto $dto -Settings $settings)
    }# process
}# function Set-DpxSiteSetting
###########
#endregion
###########
