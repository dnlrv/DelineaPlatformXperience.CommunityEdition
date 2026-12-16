###########
#region ### Get-DpxDirectoryServiceUser # CMDLETDESCRIPTION : Search the users of a directory service with the UNOFFICIAL identity search endpoint :
###########
function Get-DpxDirectoryServiceUser
{
    <#
    .SYNOPSIS
    Search the users (and optionally the service users) in one directory service of the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to search the users in one directory service - for example "find the user named alexp in the Delinea Directory". It requires an existing, valid $DPXCEConnection to exist.

    This cmdlet makes a single call to the identity directory-services/{directoryServiceUuid}/users search endpoint, scoped by the DirectoryServiceUuid that Get-DpxDirectoryService returns. Pipe Get-DpxDirectoryService straight in: each service's DirectoryServiceUuid binds to -DirectoryServiceId, so Get-DpxDirectoryService | Get-DpxDirectoryServiceUser -SearchText alexp searches every directory service.

    By default service users are excluded (Filter.ServiceUser=false), so a plain enumeration returns the tenant's human accounts; the endpoint's unfiltered search additionally surfaces dormant and system/connector records (both semantics verified live 2026-12-15). Add -ServiceUser to search service users only. This cmdlet walks every page of results automatically by following the server's _links.next cursor; each page is up to -PageSize entries (the endpoint accepts 1-100 inclusive). -PageSize changes the page size, not the number of pages walked.

    This endpoint is UNOFFICIAL: the dash-form directory-services path is not documented in any official Delinea OpenAPI spec as of 2026-12-15 and may change without notice. The documented entities/users endpoint with a directoryUuid is the candidate replacement if Delinea documents a true equivalent. The surface rejects API versions below 3.0 (UnsupportedApiVersion 400) - -ApiVersion defaults to 3.0 and can be overridden per tenant.

    Each result is a System.Management.Automation.PSCustomObject carrying the user's name, displayName, email, uuid, _drn, directoryServiceUuid, serviceUser state, and related fields exactly as the endpoint returns them.

    .INPUTS
    System.String
    You can pipe Get-DpxDirectoryService output to this cmdlet; each service's DirectoryServiceUuid binds to -DirectoryServiceId by property name.

    .OUTPUTS
    `System.Management.Automation.PSCustomObject`
    This cmdlet outputs one object per matching user, or a DPXCEException on failure.

    .EXAMPLE
    ```powershell
    Get-DpxDirectoryService | Get-DpxDirectoryServiceUser -SearchText alexp
    ```
    This will search every directory service for users whose name or display name matches "alexp", excluding service users.

    .EXAMPLE
    ```powershell
    Get-DpxDirectoryServiceUser -DirectoryServiceId 123e4567-e89b-12d3-a456-426614174000 -ServiceUser
    ```
    This will search only the service users in the directory service with that uuid.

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

        # Search service users only; when omitted, service users are excluded (Filter.ServiceUser=false).
        [Parameter(Mandatory = $false, HelpMessage = "Search service users only.")]
        [Switch]$ServiceUser,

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
        Write-Verbose ("Get-DpxDirectoryServiceUser invoked. DirectoryServiceId=[{0}] SearchText=[{1}] ServiceUser=[{2}]." -f $DirectoryServiceId, $SearchText, $ServiceUser)

        # the user collection always scopes Filter.ServiceUser: false by default (exclude service users, matching the
        # verified live call), true when -ServiceUser is set; the shared helper builds the encoded query and unwraps
        # the HAL envelope
        $querySplat = @{
            DirectoryServiceId = $DirectoryServiceId
            Collection         = 'users'
            OrderBy            = $OrderBy
            SortOrder          = $SortOrder
            PageSize           = $PageSize
            ServiceUser        = $ServiceUser.IsPresent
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

        foreach ($user in $result)
        {
            $user
        }# emit each user
    }# process
}# function Get-DpxDirectoryServiceUser
###########
#endregion
###########
