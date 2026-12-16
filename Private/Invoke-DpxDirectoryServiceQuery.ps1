###########
#region ### Invoke-DpxDirectoryServiceQuery # CMDLETDESCRIPTION : Search a directory service user/group collection with the UNOFFICIAL identity search endpoint :
###########
function Invoke-DpxDirectoryServiceQuery
{
    <#
    .SYNOPSIS
    Search the users or groups collection of one directory service and return the entries.

    .DESCRIPTION
    Searches one directory service's users or groups collection through the dash-form
    identity/api/directory-services/{directoryServiceUuid}/{collection} search endpoint and returns the entries
    unwrapped from the HAL envelope ({ totalCount, pageSize, _links, _embedded }). Used through
    Get-DpxDirectoryServiceUser and Get-DpxDirectoryServiceGroup rather than directly.

    UNOFFICIAL endpoint: the dash-form directory-services path is NOT present in any official Delinea OpenAPI spec as
    of 2026-12-15. It is live-verified but can change or break without notice; replace it with the documented
    entities/users and entities/groups endpoints (whose directoryUuid parameter scopes a search to one directory
    service) if Delinea documents a true equivalent. The query parameter names (Filter.SearchText, Filter.ServiceUser,
    OrderBy, PageSize, SortOrder, Detail) are observed from a live call, not from the spec.

    .PARAMETER DirectoryServiceId
    The uuid of the directory service whose collection to search.

    .PARAMETER Collection
    The collection to search: users or groups.

    .PARAMETER SearchText
    Free-text search term. Sent as Filter.SearchText.

    .PARAMETER ServiceUser
    When the calling cmdlet binds it, the call sends Filter.ServiceUser=true (or false when bound to $false); the
    group cmdlet never binds it, so the groups call sends no ServiceUser filter.

    .PARAMETER OrderBy
    Field the endpoint orders the results by. Default name.

    .PARAMETER SortOrder
    Asc or Desc. Default Asc.

    .PARAMETER PageSize
    Page size for the query. Default 60.

    .PARAMETER Detail
    Detail level requested from the endpoint. Default ExtendedInfo (the value verified on a live tenant).

    .INPUTS
    None. You can't pipe objects into this cmdlet.

    .OUTPUTS
    System.Management.Automation.PSCustomObject
    The directory entries (users or groups) returned by the search, or a DPXCEException on failure.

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
        # The directory service uuid whose collection to search.
        [Parameter(Mandatory = $true, HelpMessage = "Uuid of the directory service to search.")]
        [System.String]$DirectoryServiceId,

        # The collection to search: users or groups.
        [Parameter(Mandatory = $true, HelpMessage = "Collection to search (users or groups).")]
        [ValidateSet('users', 'groups')]
        [System.String]$Collection,

        # Free-text search term (Filter.SearchText).
        [Parameter(Mandatory = $false, HelpMessage = "Free-text term to search for.")]
        [System.String]$SearchText,

        # When bound, the call sends Filter.ServiceUser=true/false.
        [Parameter(Mandatory = $false)]
        [Switch]$ServiceUser,

        # Field the endpoint orders the results by.
        [Parameter(Mandatory = $false, HelpMessage = "Field to order the results by.")]
        [System.String]$OrderBy = 'name',

        # Sort direction for the results.
        [Parameter(Mandatory = $false, HelpMessage = "Sort direction for the results.")]
        [ValidateSet('Asc', 'Desc')]
        [System.String]$SortOrder = 'Asc',

        # Page size for the query. The endpoint accepts 1-100 inclusive (verified live 2026-12-15: PageSize 200 was
        # rejected with "Page size must be between 1 and 100 (inclusive).").
        [Parameter(Mandatory = $false, HelpMessage = "Page size for the query (1-100).")]
        [System.Int32][ValidateRange(1, 100)]$PageSize = 60,

        # Detail level requested from the endpoint.
        [Parameter(Mandatory = $false, HelpMessage = "Detail level requested from the endpoint.")]
        [System.String]$Detail = 'ExtendedInfo',

        # The API version the directory-services surface accepts. Versions below 3.0 are rejected with an
        # UnsupportedApiVersion 400 (verified on a live tenant 2026-12-15); 3.0 works as a query param or as an
        # X-Api-Version header. Default 3.0, sent as the api-version query parameter.
        [Parameter(Mandatory = $false, HelpMessage = "API version the directory-services surface accepts.")]
        [System.String]$ApiVersion = '3.0'
    )

    # UNOFFICIAL - dash-form directory-services/{uuid}/{collection} search endpoint. NOT present in any official
    # Delinea OpenAPI spec as of 2026-12-15 (checked against all 49 published specs); verified live on a tenant the
    # same day. The surface REJECTS the default API version (1.0) with an UnsupportedApiVersion 400; on that tenant
    # version 3.0 is accepted via query param or X-Api-Version header (verified 2026-12-15). Query params mirror the
    # verified live call.
    $uri = 'identity/api/directory-services/{0}/{1}' -f $DirectoryServiceId, $Collection
    $query = New-Object System.Collections.Generic.List[string]
    if ($null -ne $ApiVersion)
    {
        $query.Add(('api-version={0}' -f $ApiVersion))
    }# if an API version is set
    $query.Add(('Detail={0}' -f $Detail))
    if ($PSBoundParameters.ContainsKey('SearchText'))
    {
        $query.Add(('Filter.SearchText={0}' -f [uri]::EscapeDataString($SearchText)))
    }# if a search term was supplied
    if ($PSBoundParameters.ContainsKey('ServiceUser'))
    {
        # the caller scoped the user search: false excludes service users, true restricts to them
        $serviceUserValue = 'false'
        if ($ServiceUser)
        {
            $serviceUserValue = 'true'
        }# if service users only
        $query.Add(('Filter.ServiceUser={0}' -f $serviceUserValue))
    }# if the caller scoped the user search to service users
    $query.Add(('OrderBy={0}' -f $OrderBy))
    $query.Add(('PageSize={0}' -f $PageSize))
    $query.Add(('SortOrder={0}' -f $SortOrder))
    if ($query.Count -gt 0)
    {
        $uri += '?' + ($query -join '&')
    }# if any query parts

    Write-Verbose ("Invoke-DpxDirectoryServiceQuery invoked. Uri=[{0}]." -f $uri)

    # Walk every page. The endpoint pages by CURSOR: each HAL envelope carries _links.next.href with a NextLink token
    # when more results exist (verified live 2026-12-15: totalCount=170, PageSize=100, _links.next present, others
    # absent on the terminal page). Follow-up pages use ONLY the NextLink token (the server keeps the search state
    # behind it) plus the api-version this surface requires; the server's own href drops the /identity prefix and
    # bends the path case, so the token is rebuilt onto the known-good base instead of followed verbatim.
    # Emit each page's entries until no next link remains; cap at 100 pages as a safety net.
    $pageCount = 0
    while ($true)
    {
        Write-Verbose ("Directory service search page request: {0}" -f $uri)

        $response = Invoke-DpxAPI -APICall $uri -Method GET

        # surface an API error object instead of iterating on it (note: pages already emitted stay emitted)
        if ($response -is [DPXCEException])
        {
            return $response
        }# if the call returned an error envelope

        # Normalize to entries. Test the array shape FIRST - member enumeration (.Results / ._embedded) on a plain
        # array returns a non-null empty collection, so the envelope check would swallow a bare-array response.
        if ($response -is [array])
        {
            foreach ($entry in $response)
            {
                if ($null -ne $entry)
                {
                    $entry
                }# if this entry is not null
            }# foreach returned entry
        }# bare array shape
        elseif ($null -ne $response._embedded)
        {
            # HAL envelope: the entries live in _embedded.<collection>; a missing collection means an empty page
            foreach ($entry in @($response._embedded.($Collection)))
            {
                if ($null -ne $entry)
                {
                    $entry
                }# if this entry is not null
            }# foreach returned entry
        }# HAL envelope shape
        elseif ($null -ne $response)
        {
            $response
        }# single object shape

        # next page cursor: _links.next is { href, method } with a NextLink token, or a bare href string
        $token = $null
        if ($null -ne $response -and $null -ne $response._links)
        {
            $next = $response._links.next
            $href = $null
            if ($next -is [string])
            {
                $href = $next
            }# a bare href string
            elseif ($null -ne $next)
            {
                $href = $next.href
            }# a HAL link object
            if ($null -ne $href)
            {
                $at = $href.IndexOf('NextLink=')
                if ($at -ge 0)
                {
                    $token = $href.Substring($at + 9)
                }# if the href carries a NextLink token
            }# if a next href exists
        }# if the envelope advertises a next page

        if ($null -eq $token)
        {
            break
        }# if no next page

        $pageCount += 1
        if ($pageCount -ge 100)
        {
            Write-Verbose "Truncating: next page cursor still present after 100 pages."
            break
        }# safety cap

        # follow-up page: only NextLink (which carries the server-side search state) plus the required api-version
        $uri = 'identity/api/directory-services/{0}/{1}?NextLink={2}' -f $DirectoryServiceId, $Collection, $token
        if ($null -ne $ApiVersion)
        {
            $uri += ('&api-version={0}' -f $ApiVersion)
        }# if an API version is set
    }# while walking pages
}# function Invoke-DpxDirectoryServiceQuery
###########
#endregion
###########
