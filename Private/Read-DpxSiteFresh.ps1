###########
#region ### Read-DpxSiteFresh # Fetch the current SiteDto without assuming a snapshot is current :
###########
function Read-DpxSiteFresh
{
    <#
    .SYNOPSIS
    Fetch the current state of an Engine Management Site from the Platform.

    .DESCRIPTION
    Private helper. GETs engine-pool/api/Sites/{id} and returns the unwrapped SiteDto. The
    Platform rewrites a Site's settings map and stamp in the background, so every Set*Site*
    cmdlet merges onto this fresh read rather than a snapshot captured by Get-DpxSite.

    Returns the SiteDto object on success, the API error object (DPXCEException) on a failed
    fetch, or nothing when the endpoint returns no body. The caller checks the first two
    shapes and stops when either arrives.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-24
    - Version: 1.3.5
    - Prerequisites: An active $DPXCEConnection

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding()]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]$SiteId
    )

    # the by-id read answers with SiteView { site: SiteDto }; guard a bare DTO response too
    $view = Invoke-DpxAPI -APICall ("engine-pool/api/Sites/{0}" -f $SiteId) -Method GET

    # surface an API error object instead of treating it as a Site to merge
    if ($view -is [DPXCEException])
    {
        return $view
    }# if the fetch returned an error envelope

    # a null result means the tenant returned nothing; guard before dereferencing .site
    if ($null -eq $view)
    {
        return
    }# if the fetch returned nothing

    if ($null -ne $view.site)
    {
        return $view.site
    }# if the response wrapped the Site in SiteView
    return $view
}# function Read-DpxSiteFresh
###########
#endregion
###########
