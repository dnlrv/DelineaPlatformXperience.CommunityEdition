###########
#region ### Invoke-DpxEntitySearch # CMDLETDESCRIPTION : Search the identity entities (users or groups) on the documented entities surface :
###########
function Invoke-DpxEntitySearch
{
    <#
    .SYNOPSIS
    Search the identity entities (users or groups) across one or all directory services.

    .DESCRIPTION
    Private helper. Searches the documented identity/api/entities/{collection} search
    endpoint and returns the matching identity entities, used through Search-DpxUser and
    Search-DpxGroup rather than directly.

    The endpoint is documented (identity.publicapi.json): GET /api/entities/users and
    /api/entities/groups take a filter query parameter ("starts with pattern to match
    against name or display name") plus an optional directoryUuid that limits results to one
    directory service. When directoryUuid is omitted the search spans ALL directory services
    in one call - no per-directory loop is needed. Live-verified on the lab tenant
    (2026-12-30): /api/entities/users?filter=daniel&detail=false returned the matching
    IdentityEntity from the connected directory with no directoryUuid supplied.

    The 200 is documented only as "List of User/Group IdentityEntity" (no schema $ref), so
    the helper normalizes defensively: a bare array, a wrapped { ... items ... } shape, or a
    single object all reduce to the row list. Each returned row is emitted as-is; the calling
    Search cmdlet wraps it in DpxSubject.

    .PARAMETER Collection
    The entity collection to search: users or groups.

    .PARAMETER Filter
    The search term, sent as the filter query parameter (server-side starts-with match on
    name or display name).

    .PARAMETER DirectoryUuid
    When supplied, limits the search to one directory service; when omitted, all directories
    are searched in one call (the documented default).

    .INPUTS
    None. You can't pipe objects into this cmdlet.

    .OUTPUTS
    System.Management.Automation.PSCustomObject
    The matching identity entities, or a DPXCEException on failure.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-30
    - Version: 1.4.0
    - Prerequisites: An active $DPXCEConnection

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding()]
    param
    (
        # The entity collection to search: users or groups.
        [Parameter(Mandatory = $true, Position = 0, HelpMessage = "Entity collection to search (users or groups).")]
        [ValidateSet('users', 'groups')]
        [System.String]$Collection,

        # Search term for the filter query parameter.
        [Parameter(Mandatory = $true, Position = 1, HelpMessage = "Search term to filter by.")]
        [System.String]$Filter,

        # Optional directory service uuid to limit the search to one directory.
        [Parameter(Mandatory = $false, HelpMessage = "Limit the search to one directory service.")]
        [Alias('DirectoryServiceId')]
        [System.String]$DirectoryUuid
    )

    Write-Verbose ("Invoke-DpxEntitySearch invoked. Collection=[{0}] Filter=[{1}] DirectoryUuid=[{2}]." -f $Collection, $Filter, $DirectoryUuid)

    # build the search URI. detail=false matches the verified live call (extended PII stays
    # off by default); the filter is escaped as a query value.
    $uri = ('identity/api/entities/{0}?filter={1}&detail=false' -f $Collection, [uri]::EscapeDataString($Filter))
    if ($PSBoundParameters.ContainsKey('DirectoryUuid'))
    {
        $uri += ('&directoryUuid={0}' -f [uri]::EscapeDataString($DirectoryUuid))
    }# if the search is scoped to one directory

    Write-Verbose ("Entity search URI: {0}" -f $uri)

    # Invoke-DpxAPI unwraps the standard { success, result } envelope (and records wrappers),
    # so what comes back is already the payload: a bare array, a single entity, or an error.
    $response = Invoke-DpxAPI -APICall $uri -Method GET

    # surface an API error object instead of iterating on it
    if ($response -is [DPXCEException])
    {
        return $response
    }# if the call returned an error envelope

    # a null result means the endpoint returned nothing
    if ($null -eq $response)
    {
        return
    }# if the endpoint returned nothing

    # Normalize to rows. Test the array shape FIRST - member enumeration (.items) on a plain
    # array returns a non-null empty collection, so the wrapper check would swallow a bare
    # array and emit nothing.
    $rows = @()
    if ($response -is [array])
    {
        $rows = @($response)
    }# bare array shape
    elseif ($null -ne $response.PSObject.Properties['items'])
    {
        # a defensive wrapper shape: { items: [...] }
        $rows = @($response.items)
    }# wrapper shape
    else
    {
        # a single entity object
        $rows = @($response)
    }# single object shape

    foreach ($row in $rows)
    {
        if ($null -ne $row)
        {
            $row
        }# if this row is not null
    }# foreach returned row
}# function Invoke-DpxEntitySearch
###########
#endregion
###########
