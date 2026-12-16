###########
#region ### Get-DpxDirectoryServiceGroup # CMDLETDESCRIPTION : Search the groups of a directory service with the UNOFFICIAL identity search endpoint :
###########
function Get-DpxDirectoryServiceGroup
{
    <#
    .SYNOPSIS
    Search the groups in one directory service of the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to search the groups in one directory service - for example "find the group named Domain Admins in the AD directory service". It requires an existing, valid $DPXCEConnection to exist.

    This cmdlet makes a single call to the identity directory-services/{directoryServiceUuid}/groups search endpoint, scoped by the DirectoryServiceUuid that Get-DpxDirectoryService returns. Pipe Get-DpxDirectoryService straight in: each service's DirectoryServiceUuid binds to -DirectoryServiceId, so Get-DpxDirectoryService | Get-DpxDirectoryServiceGroup -SearchText Admins searches every directory service.

    This cmdlet walks every page of results automatically by following the server's _links.next cursor (verified live 2026-12-15); each page is up to -PageSize entries (the endpoint accepts 1-100 inclusive). -PageSize changes the page size, not the number of pages walked.

    This endpoint is UNOFFICIAL: the dash-form directory-services path is not documented in any official Delinea OpenAPI spec as of 2026-12-15 and may change without notice. The documented entities/groups endpoint with a directoryUuid is the candidate replacement if Delinea documents a true equivalent. The group call sends no Filter.ServiceUser value (that filter applies to the users collection only). The surface rejects API versions below 3.0 (UnsupportedApiVersion 400) - -ApiVersion defaults to 3.0 and can be overridden per tenant.

    Each result is a System.Management.Automation.PSCustomObject carrying the group's name, displayName, uuid, _drn, directoryServiceUuid, and related fields exactly as the endpoint returns them.

    .INPUTS
    System.String
    You can pipe Get-DpxDirectoryService output to this cmdlet; each service's DirectoryServiceUuid binds to -DirectoryServiceId by property name.

    .OUTPUTS
    `System.Management.Automation.PSCustomObject`
    This cmdlet outputs one object per matching group, or a DPXCEException on failure.

    .EXAMPLE
    ```powershell
    Get-DpxDirectoryService | Get-DpxDirectoryServiceGroup -SearchText Admins
    ```
    This will search every directory service for groups whose name or display name matches "Admins".

    .EXAMPLE
    ```powershell
    Get-DpxDirectoryServiceGroup -DirectoryServiceId 123e4567-e89b-12d3-a456-426614174000
    ```
    This will return every group in the directory service with that uuid.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-15
    - Version: 1.2.0
    - Prerequisites: An active $DPXCEConnection
    - Permissions: Depends on the target endpoint.

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding()]
    param
    (
        # The directory service uuid to search (piped from Get-DpxDirectoryService by property name).
        [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true,
            HelpMessage = "Uuid of the directory service to search.")]
        [Alias('DirectoryServiceUuid', 'Id')]
        [System.String]$DirectoryServiceId,

        # Free-text term to search for (Filter.SearchText).
        [Parameter(Mandatory = $false, HelpMessage = "Free-text term to search for.")]
        [System.String]$SearchText,

        # Field the endpoint orders the results by.
        [Parameter(Mandatory = $false, HelpMessage = "Field to order the results by.")]
        [System.String]$OrderBy = 'name',

        # Sort direction for the results.
        [Parameter(Mandatory = $false, HelpMessage = "Sort direction for the results.")]
        [ValidateSet('Asc', 'Desc')]
        [System.String]$SortOrder = 'Asc',

        # Page size for the query. The endpoint accepts 1-100 inclusive (verified live 2026-12-15).
        [Parameter(Mandatory = $false, HelpMessage = "Page size for the query (1-100).")]
        [System.Int32][ValidateRange(1, 100)]$PageSize = 60,

        # API version the directory-services surface accepts. Below 3.0 the surface 400s with UnsupportedApiVersion;
        # 3.0 is verified working on a live tenant. Default 3.0.
        [Parameter(Mandatory = $false, HelpMessage = "API version the directory-services surface accepts.")]
        [System.String]$ApiVersion = '3.0'
    )

    process
    {
        Write-Verbose ("Get-DpxDirectoryServiceGroup invoked. DirectoryServiceId=[{0}] SearchText=[{1}]." -f $DirectoryServiceId, $SearchText)

        # groups carry no serviceUser concept, so no Filter.ServiceUser is sent for this collection; the shared
        # helper builds the encoded query and unwraps the HAL envelope
        $querySplat = @{
            DirectoryServiceId = $DirectoryServiceId
            Collection         = 'groups'
            OrderBy            = $OrderBy
            SortOrder          = $SortOrder
            PageSize           = $PageSize
        }
        if ($PSBoundParameters.ContainsKey('SearchText'))
        {
            $querySplat['SearchText'] = $SearchText
        }# if a search term was supplied
        if ($null -ne $ApiVersion)
        {
            $querySplat['ApiVersion'] = $ApiVersion
        }# if an API version is set

        $result = Invoke-DpxDirectoryServiceQuery @querySplat

        # surface an API error object instead of iterating on it
        if ($result -is [DPXCEException])
        {
            return $result
        }# if the call returned an error envelope

        foreach ($group in $result)
        {
            $group
        }# emit each group
    }# process
}# function Get-DpxDirectoryServiceGroup
###########
#endregion
###########
