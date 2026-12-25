###########
#region ### Set-DpxSite # CMDLETDESCRIPTION : Updates scalar fields on an Engine Management Site :
###########
function Set-DpxSite
{
    <#
    .SYNOPSIS
    Update an existing Site on the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to update a Site on a connected Delinea Platform instance - an Engine Management Site that groups the workloads and engines of a deployment. It requires an existing, valid $DPXCEConnection to exist.

    This cmdlet calls the documented engine-pool/api/Sites endpoint (PUT) - the Platform's update operation for Sites. The request body wraps the updated Site in a 'site' root object ({ site: { id, name, ... } }), and the Platform answers with the saved Site in a SiteView response.

    There are two ways to target the Site to update:
    - Pipe a DpxSite object (from Get-DpxSite) - its Id selects the Site, and any -Description/-AllowSupportToViewData parameters you pass apply on top of the current state.
    - Pass -SiteId to fetch the Site, apply your overrides, and save the merged result.

    Either way, this cmdlet always re-fetches the Site from the Platform before saving. The Platform rewrites a Site's settings map and optimistic-concurrency stamp itself in the background, so a snapshot captured by Get-DpxSite can already be stale by the time you save - merging onto a fresh read prevents the save from pushing back (and clobbering) state the user never touched. The piped object selects which Site, it is never the merge base.

    This cmdlet changes only the whole-value scalar fields - Description and AllowSupportToViewData. The default-Site flag is deliberately NOT settable: the Platform offers no way to change which Site is the default (there is a reserved 'Default' Site, and the API rejects any attempt to promote another Site into that role), so the current flag is always preserved. A Site's settings and secrets maps are preserved exactly as the Platform has them and are edited by dedicated cmdlets, because replacing them wholesale would wipe the per-workload configuration the Platform manages.

    The save is confirmed before it runs (SupportsShouldProcess). Under -WhatIf the cmdlet fetches the current Site (a read changes nothing) and shows what would be saved without calling the update endpoint. On success the saved Site is returned as a DpxSite object (PSTypeName 'Delinea.Platform.EngineManagement.Site').

    .INPUTS
    DpxSite
    You can pipe a DpxSite object from Get-DpxSite to this cmdlet; its Id selects the Site to update and must be present.

    .OUTPUTS
    `DpxSite`
    This cmdlet outputs one DpxSite object describing the saved Site.

    .EXAMPLE
    ```powershell
    Get-DpxSite -Name "Finance Production" | Set-DpxSite -Description "Production engines for finance"
    ```
    This will pipe the Site named "Finance Production" and override its description, keeping every other field just as the Platform has it.

    .EXAMPLE
    ```powershell
    Set-DpxSite -SiteId 12345678-1234-1234-1234-1234567890ab -AllowSupportToViewData $true
    ```
    This will fetch that Site, allow Delinea support staff to view its data, and save it.

    .EXAMPLE
    ```powershell
    Get-DpxSite -Name "Finance Production" | Set-DpxSite -Description "New description" -WhatIf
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

        # Override the Site description. Omit to keep the Platform's current value.
        [Parameter(Mandatory = $false, ParameterSetName = 'ByObject')]
        [Parameter(Mandatory = $false, ParameterSetName = 'ById')]
        [System.String]$Description,

        # Override whether Delinea support staff may view this Site's data.
        [Parameter(Mandatory = $false, ParameterSetName = 'ByObject')]
        [Parameter(Mandatory = $false, ParameterSetName = 'ById')]
        [Nullable[System.Boolean]]$AllowSupportToViewData
    )

    process
    {
        Write-Verbose ("Set-DpxSite invoked. Parameter set [{0}]. SiteId=[{1}]." -f $PSCmdlet.ParameterSetName, $SiteId)

        # Resolve the target Site id. The piped Site must carry an Id - a Site without one
        # cannot be updated, and a hollow piped object must not turn into a garbage lookup.
        if ($PSCmdlet.ParameterSetName -eq 'ByObject')
        {
            if ([System.String]::IsNullOrEmpty($Site.Id))
            {
                throw "Set-DpxSite requires a Site with an Id to update. The piped Site has none - use New-DpxSite to create a fresh Site."
            }# if the piped Site is not tied to an existing entity

            $SiteId = $Site.Id
        }# ByObject

        # Both parameter sets merge onto a FRESH read (see Read-DpxSiteFresh). The Platform
        # rewrites a Site's settings map and stamp itself in the background, so a piped
        # snapshot is already stale - the fresh fetch is what builds the merge base. This read
        # is allowed before the ShouldProcess gate: a GET changes nothing, and the preview
        # needs the current state.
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

        # This cmdlet only owns the scalar fields. The settings map is normalized to a mutable
        # hashtable for the save seam and passes through unchanged; the secrets map passes
        # through inside Save-DpxSite exactly as the Platform has it.
        $settings = ConvertTo-DpxHashtable $dto.settings

        # confirm before calling the update endpoint. Under -WhatIf ShouldProcess returns false
        # here, so the write never fires; the read-only fetch already ran because the preview
        # needs the current state (and a GET changes nothing).
        if (-not $PSCmdlet.ShouldProcess($dto.name, ("Update Site {0}" -f $SiteId)))
        {
            return
        }# if the user declined the ShouldProcess prompt / running under -WhatIf

        # Save-DpxSite owns the PUT seam and wrapper. Scalar overrides are passed only when
        # bound; the helper falls back to the fresh DTO's values for anything not named. The
        # default-Site flag is never passed - the Platform does not allow changing it, and
        # Save-DpxSite echoes the fresh DTO's flag as-is.
        $saveParams = @{
            Dto      = $dto
            Settings = $settings
        }
        if ($PSBoundParameters.ContainsKey('Description'))
        {
            $saveParams.Description = $Description
        }# if a description override was supplied
        if ($PSBoundParameters.ContainsKey('AllowSupportToViewData'))
        {
            $saveParams.AllowSupportToViewData = $AllowSupportToViewData
        }# if a support-view override was supplied

        return (Save-DpxSite @saveParams)
    }# process
}# function Set-DpxSite
###########
#endregion
###########
