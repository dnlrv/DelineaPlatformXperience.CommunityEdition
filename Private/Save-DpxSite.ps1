###########
#region ### Save-DpxSite # The UpdateSiteCommand seam: PUT a merged Site and wrap the response :
###########
function Save-DpxSite
{
    <#
    .SYNOPSIS
    Save a merged Site to the Engine Management surface and wrap the response.

    .DESCRIPTION
    Private helper. Every Set*Site* cmdlet funnels through this seam: it builds the
    UpdateSiteCommand body ({ site: SiteDto }) from a fresh SiteDto and the merged settings
    map, PUTs it to the documented engine-pool/api/Sites endpoint, and wraps the SiteView
    response in a DpxSite.

    Scalar fields (Description, AllowSupportToViewData) fall back to the fresh DTO's values
    when the caller does not name them, so a full save can never blank a field the caller did
    not intend to change. The settings map passes through exactly as given (already merged by
    the caller), and the secrets map passes through from the fresh DTO. The default-Site flag
    is not overridable here: the Platform offers no way to change which Site is the default
    (there is a reserved 'Default' Site and the API rejects the change), so the fresh DTO's
    flag is always echoed back as-is.

    Returns a DpxSite on success, the API error object (DPXCEException) on a failed save, or
    nothing when the endpoint returns no body. The caller passes the result straight through.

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
        # The fresh SiteDto the merge is based on (see Read-DpxSiteFresh).
        [Parameter(Mandatory = $true)]
        [System.Object]$Dto,

        # The merged settings map (already mutated by the caller, if the change is a setting).
        [Parameter(Mandatory = $true)]
        [System.Collections.Hashtable]$Settings,

        # Override the Site description. Omit to keep the fresh DTO's value.
        [Parameter(Mandatory = $false)]
        [System.String]$Description,

        # Override the support-view flag. Omit to keep the fresh DTO's value.
        [Parameter(Mandatory = $false)]
        [Nullable[System.Boolean]]$AllowSupportToViewData
    )

    # scalar merge: a named value wins, otherwise the fresh DTO's current value is echoed back.
    # The merged* locals are named to avoid the case-insensitive variable collision with the
    # Description/AllowSupportToViewData parameters (same trap as Get-DpxSiteSetting).
    $mergedDescription = $Dto.description
    if ($PSBoundParameters.ContainsKey('Description'))
    {
        $mergedDescription = $Description
    }# if a description override was supplied
    $mergedSupportView = $Dto.allowSupportToViewData
    if ($PSBoundParameters.ContainsKey('AllowSupportToViewData'))
    {
        $mergedSupportView = $AllowSupportToViewData
    }# if a support-view override was supplied

    # Build the UpdateSiteCommand body from the fresh DTO: every editable field is echoed back
    # so a full save cannot blank a field the caller did not name. Server-managed fields (drn,
    # created/modified audit) are not sent back. Keys are camelCase, matching SiteDto.
    $siteBody = @{
        id                     = $Dto.id
        name                   = $Dto.name
        description            = $mergedDescription
        isDefault              = $Dto.isDefault
        allowSupportToViewData = $mergedSupportView
        settings               = $Settings
        secrets                = $Dto.secrets
        stamp                  = $Dto.stamp
    }

    $payload = @{
        site = $siteBody
    }

    # PUT /api/Sites is a documented synchronous update; it goes straight through Invoke-DpxAPI.
    $data = Invoke-DpxAPI -APICall 'engine-pool/api/Sites' -Method PUT -Body ($payload | ConvertTo-Json -Depth 6)

    # surface an API error object instead of treating it as a saved Site
    if ($data -is [DPXCEException])
    {
        return $data
    }# if the call returned an error envelope

    # a null result means nothing came back to wrap; the save either succeeded silently or
    # was rejected with a non-throwing response
    if ($null -eq $data)
    {
        return
    }# if the endpoint returned nothing

    # PUT /api/Sites answers with SiteView { site: SiteDto }. Guard a bare SiteDto response
    # too, so an unexpected shape cannot become an empty fake DpxSite (member enumeration on
    # an object without the property yields null).
    if ($null -ne $data.site)
    {
        return [DpxSite]::new($data.site)
    }# if the response wrapped the Site in SiteView
    return [DpxSite]::new($data)
}# function Save-DpxSite
###########
#endregion
###########
