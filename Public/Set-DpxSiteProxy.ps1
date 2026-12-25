###########
#region ### Set-DpxSiteProxy # CMDLETDESCRIPTION : Sets the outbound proxy configuration on an Engine Management Site :
###########
function Set-DpxSiteProxy
{
    <#
    .SYNOPSIS
    Set the outbound proxy configuration on an existing Site on the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to set a Site's outbound proxy - the proxy address, port, and local-connection override that the Platform's Site view shows in its proxy section. It requires an existing, valid $DPXCEConnection to exist.

    This cmdlet updates the Site through the documented engine-pool/api/Sites endpoint (PUT), the Platform's single save operation for Sites. It always re-fetches the Site from the Platform before saving - the Platform rewrites a Site's settings map and stamp itself in the background, so a snapshot from Get-DpxSite can already be stale - then writes the proxy keys into the Site-level defaults bucket (the all-zero workload id 00000000-0000-0000-0000-000000000000) and saves the whole Site, leaving every other setting untouched.

    The proxy is stored as the settings keys Proxy:Address, Proxy:Port, and Proxy:OverrideLocal in that bucket - the exact location and key names the Platform's own GUI writes when its proxy section is saved. The OpenAPI spec models a Site's settings as an opaque map and does not enumerate these keys, so they are taken from the observed behavior of the product's own UI rather than from the spec. At least one of -ProxyAddress, -ProxyPort, or -OverrideLocal must be supplied; keys you do not pass are left exactly as the Platform has them. There are no credential fields here today, matching the GUI.

    The save is confirmed before it runs (SupportsShouldProcess), so under -WhatIf the cmdlet fetches the current Site (a read changes nothing) and shows what would be saved without calling the update endpoint. On success the saved Site is returned as a DpxSite object (PSTypeName 'Delinea.Platform.EngineManagement.Site').

    .INPUTS
    DpxSite
    You can pipe a DpxSite object from Get-DpxSite to this cmdlet; its Id selects the Site to update and must be present.

    .OUTPUTS
    `DpxSite`
    This cmdlet outputs one DpxSite object describing the saved Site.

    .EXAMPLE
    ```powershell
    Get-DpxSite -Name "LalalaSite" | Set-DpxSiteProxy -ProxyAddress "fqdn.proxy.example.com" -ProxyPort 30000 -OverrideLocal $true
    ```
    This will set LalalaSite's proxy address, port, and its local-connection override in one save, leaving every other setting untouched.

    .EXAMPLE
    ```powershell
    Set-DpxSiteProxy -SiteId 12345678-1234-1234-1234-1234567890ab -ProxyAddress "fqdn.proxy.example.com" -WhatIf
    ```
    This will fetch that Site and show what the update would do without calling the API, since the cmdlet supports ShouldProcess.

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

        # The proxy host name or IP address (stored as the Proxy:Address setting key).
        [Parameter(Mandatory = $false, ParameterSetName = 'ByObject')]
        [Parameter(Mandatory = $false, ParameterSetName = 'ById')]
        [System.String]$ProxyAddress,

        # The proxy port (stored as the Proxy:Port setting key).
        [Parameter(Mandatory = $false, ParameterSetName = 'ByObject')]
        [Parameter(Mandatory = $false, ParameterSetName = 'ById')]
        [System.String]$ProxyPort,

        # Whether the proxy also applies to addresses on the Site's own network (stored as the
        # Proxy:OverrideLocal setting key, as the lowercase string the Platform's GUI writes).
        [Parameter(Mandatory = $false, ParameterSetName = 'ByObject')]
        [Parameter(Mandatory = $false, ParameterSetName = 'ById')]
        [Nullable[System.Boolean]]$OverrideLocal
    )

    process
    {
        Write-Verbose ("Set-DpxSiteProxy invoked. Parameter set [{0}]. SiteId=[{1}]. ProxyAddress=[{2}] ProxyPort=[{3}]." -f $PSCmdlet.ParameterSetName, $SiteId, $ProxyAddress, $ProxyPort)

        # Require at least one proxy field - a call that changes nothing is a mistake, not a save.
        if ((-not $PSBoundParameters.ContainsKey('ProxyAddress')) -and
            (-not $PSBoundParameters.ContainsKey('ProxyPort')) -and
            (-not $PSBoundParameters.ContainsKey('OverrideLocal')))
        {
            throw "Set-DpxSiteProxy requires at least one of -ProxyAddress, -ProxyPort, or -OverrideLocal."
        }# if no proxy field was supplied

        # Resolve the target Site id. The piped Site must carry an Id - a Site without one
        # cannot be updated, and a hollow piped object must not turn into a garbage lookup.
        if ($PSCmdlet.ParameterSetName -eq 'ByObject')
        {
            if ([System.String]::IsNullOrEmpty($Site.Id))
            {
                throw "Set-DpxSiteProxy requires a Site with an Id to update. The piped Site has none - use Get-DpxSite to fetch a real Site first."
            }# if the piped Site is not tied to an existing entity

            $SiteId = $Site.Id
        }# ByObject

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
        # and make sure the Site-level defaults bucket (the all-zero workload id, where the
        # GUI writes the proxy keys) exists before setting into it.
        $settings = ConvertTo-DpxHashtable $dto.settings
        $targetWorkload = '00000000-0000-0000-0000-000000000000'
        if (-not $settings.ContainsKey($targetWorkload))
        {
            $settings[$targetWorkload] = @{}
        }# if the Site-level defaults bucket does not exist yet
        $bucket = $settings[$targetWorkload]
        if ($bucket -isnot [System.Collections.IDictionary])
        {
            $settings[$targetWorkload] = @{}
            $bucket = $settings[$targetWorkload]
        }# if the existing bucket is not a map (defensive; replace it)

        # Apply the bound proxy fields as the setting keys the Platform's own GUI writes.
        # The key namespace (Proxy:Address / Proxy:Port / Proxy:OverrideLocal) and the
        # all-zero-bucket location are observed from the platform UI's own save request, not
        # from the OpenAPI spec, which models settings as an opaque map.
        if ($PSBoundParameters.ContainsKey('ProxyAddress'))
        {
            $bucket['Proxy:Address'] = $ProxyAddress
        }# if a proxy address was supplied
        if ($PSBoundParameters.ContainsKey('ProxyPort'))
        {
            $bucket['Proxy:Port'] = $ProxyPort
        }# if a proxy port was supplied
        if ($PSBoundParameters.ContainsKey('OverrideLocal'))
        {
            # the GUI writes the lowercase string form ("true" / "false")
            if ($OverrideLocal)
            {
                $bucket['Proxy:OverrideLocal'] = 'true'
            }# if the override is on
            else
            {
                $bucket['Proxy:OverrideLocal'] = 'false'
            }# if the override is off
        }# if a local-override flag was supplied

        # confirm before calling the update endpoint. Under -WhatIf ShouldProcess returns false
        # here, so the write never fires; the read-only fetch already ran because the preview
        # needs the current state (and a GET changes nothing).
        if (-not $PSCmdlet.ShouldProcess($dto.name, ("Set Site proxy (Proxy:Address, Proxy:Port, Proxy:OverrideLocal)")))
        {
            return
        }# if the user declined the ShouldProcess prompt / running under -WhatIf

        # Save-DpxSite owns the PUT seam and wrapper; the scalars fall back to the fresh DTO.
        return (Save-DpxSite -Dto $dto -Settings $settings)
    }# process
}# function Set-DpxSiteProxy
###########
#endregion
###########
