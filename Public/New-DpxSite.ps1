###########
#region ### New-DpxSite # CMDLETDESCRIPTION : Creates a Site on the Platform Engine Management surface :
###########
function New-DpxSite
{
    <#
    .SYNOPSIS
    Create a new Site on the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to create a Site on a connected Delinea Platform instance - an Engine Management Site that groups the workloads and engines of a deployment. It requires an existing, valid $DPXCEConnection to exist.

    This cmdlet calls the documented engine-pool/api/Sites endpoint (POST) - the Platform's create operation for Sites. The request body wraps the new Site in a 'site' root object ({ site: { name, ... } }), and the Platform answers with the saved Site in a SiteView response. This cmdlet mirrors the GUI's create-Site form, which asks only for a name and an optional description - richer configuration (per-workload settings, the proxy section) belongs to the dedicated update cmdlets (Set-DpxSiteSetting, Set-DpxSiteProxy), not the create path.

    The create is confirmed before it runs (SupportsShouldProcess), so under -WhatIf the cmdlet shows what would be created without calling the API. Because this cmdlet is the create path it never sends an id, drn, or stamp, so an existing Site can never be overwritten by it.

    .INPUTS
    None
    You can't pipe objects into this cmdlet.

    .OUTPUTS
    `DpxSite`
    This cmdlet outputs one DpxSite object describing the Site that was created, including the id, drn, and stamp the Platform assigned to it.

    .EXAMPLE
    ```powershell
    New-DpxSite -Name "Finance Production"
    ```
    This will create a Site named "Finance Production" and return the saved DpxSite object.

    .EXAMPLE
    ```powershell
    New-DpxSite -Name "Finance Production" -Description "Production engines for finance"
    ```
    This will create a Site named "Finance Production" with a purpose description and return the saved DpxSite object.

    .EXAMPLE
    ```powershell
    New-DpxSite -Name "Finance Production" -WhatIf
    ```
    This will show what the create would do without calling the API, since the cmdlet supports ShouldProcess.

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
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param
    (
        # The display name for the new Site.
        [Parameter(Mandatory = $true, Position = 0, HelpMessage = "Name for the new Site.")]
        [System.String]$Name,

        # A free-text description of the Site's purpose.
        [Parameter(Mandatory = $false)]
        [System.String]$Description
    )

    process
    {
        Write-Verbose ("New-DpxSite invoked. Name=[{0}] Description=[{1}]." -f $Name, $Description)

        # confirm before calling the create endpoint. Under -WhatIf ShouldProcess returns
        # false here, so the cmdlet exits before building the body or touching the network.
        if (-not $PSCmdlet.ShouldProcess($Name, ("Create Site")))
        {
            return
        }# if the user declined the ShouldProcess prompt / running under -WhatIf

        # Build the AddSiteCommand body. The engine-pool surface wraps the SiteDto in a
        # 'site' root ({ site: { name, ... } }) with camelCase keys, unlike the identity
        # save surface's PascalCase 'settings' wrapper. Only bound parameters are sent,
        # so an unset optional field is omitted rather than sent as an empty value that
        # could clobber a tenant default. No id, drn, or stamp is ever sent on this
        # create path - the Platform assigns them.
        $site = @{
            name = $Name
        }
        if ($PSBoundParameters.ContainsKey('Description'))
        {
            $site.description = $Description
        }# if a description was supplied

        $payload = @{
            site = $site
        }

        # POST /api/Sites is a documented synchronous create; it goes straight through
        # Invoke-DpxAPI with no surface helper or async envelope to resolve.
        $data = Invoke-DpxAPI -APICall 'engine-pool/api/Sites' -Method POST -Body ($payload | ConvertTo-Json -Depth 6)

        # surface an API error object instead of treating it as a saved Site
        if ($data -is [DPXCEException])
        {
            return $data
        }# if the call returned an error envelope

        # a null result means nothing came back to wrap; the create either succeeded
        # silently or was rejected with a non-throwing response
        if ($null -eq $data)
        {
            return
        }# if the endpoint returned nothing

        # POST /api/Sites answers with SiteView { site: SiteDto }. Guard a bare SiteDto
        # response too, so an unexpected shape cannot become an empty fake DpxSite
        # (member enumeration on an object without the property yields null).
        if ($null -ne $data.site)
        {
            [DpxSite]::new($data.site)
        }# if the response wrapped the Site in SiteView
        else
        {
            [DpxSite]::new($data)
        }# else the response was the DTO itself
    }# process
}# function New-DpxSite
###########
#endregion
###########
