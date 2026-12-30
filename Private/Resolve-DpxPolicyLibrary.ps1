###########
#region ### Resolve-DpxPolicyLibrary # CMDLETDESCRIPTION : Resolve the Policy Library an access-policy create must target, or fail loudly :
###########
function Resolve-DpxPolicyLibrary
{
    <#
    .SYNOPSIS
    Resolve the Policy Library an access-policy create must target.

    .DESCRIPTION
    Private helper. Every access-policy New cmdlet needs the id of its enforcement-point
    Policy Library to build the create payload. This resolver finds that library in the
    tenant's catalog, keyed on the library's localization key (Name) - the same plc.* key
    the Platform's create wizard groups by - so that no tenant-scoped library UUID is ever
    hardcoded in the module.

    The Platform catalog carries MULTIPLE libraries per action id (for example, two Login
    libraries and four Elevation libraries), because the same enforcement point
    exists in agent variants: the Platform Agent and the Privilege Control Agent, plus
    Server Suite and PRA families. The access-policy New cmdlets target the Platform Agent,
    whose libraries carry the distinct name key suffix (for example
    plc.endpoint-login-platform-agent-policy-name). Resolution therefore:

      1. Walks api/PolicyLibrary/list page by page.
      2. Keeps User-level libraries.
      3. Matches the expected Name key exactly (the localization key, not the display
         name, so the match is not locale-dependent).
      4. Sanity-checks the expected action id (Login / Elevation) - a name key that maps
         to a different action is a catalog anomaly worth surfacing, not silently trusting.

    A single survivor is returned as a DpxPolicyLibrary; zero or multiple survivors return
    a DPXCEException that lists the matching-side User-level candidates (name, action,
    display name) so the caller can investigate or fall back to the explicit -LibraryId
    override (the escape hatch). Return nothing when the catalog returns nothing at all.

    .OUTPUTS
    `DpxPolicyLibrary`
    The resolved library on success, or a DPXCEException when resolution fails.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-29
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
        # The exact localization key (Name) of the library to resolve, e.g.
        # plc.endpoint-login-platform-agent-policy-name.
        [Parameter(Mandatory = $true, Position = 0)]
        [System.String]$ExpectedName,

        # The action id the resolved library must expose (Login or Elevation). A name key
        # whose action does not match is a catalog anomaly and fails resolution.
        [Parameter(Mandatory = $true, Position = 1)]
        [ValidateSet('Login', 'Elevation')]
        [System.String]$ExpectedActionId,

        # Explicit library id to use instead of catalog resolution (escape hatch).
        [Parameter(Mandatory = $false)]
        [Alias('Id')]
        [System.String]$LibraryId,

        # Human label for the enforcement point, used in verbosity and error text.
        [Parameter(Mandatory = $false)]
        [System.String]$Label = $ExpectedName
    )

    Write-Verbose ("Resolve-DpxPolicyLibrary invoked. ExpectedName=[{0}] ExpectedActionId=[{1}] LibraryId=[{2}]." -f $ExpectedName, $ExpectedActionId, $LibraryId)

    # Escape hatch: the caller pinned a specific library. Get it by id and verify it truly
    # exposes the enforcement point's action; a mismatch is a real mistake, not a thing to
    # paper over silently (the name is NOT checked here - an explicit override may pick a
    # legitimately different library with the same action).
    if ($PSBoundParameters.ContainsKey('LibraryId'))
    {
        $result = Invoke-DpxPolicyAPI -APICall ("api/PolicyLibrary/{0}" -f $LibraryId) -Method GET

        # surface an API error object instead of silently building an empty entry
        if ($result -is [DPXCEException])
        {
            return $result
        }# if the call returned an error envelope

        # a null result means the id does not exist on the tenant
        if ($null -eq $result)
        {
            $msg = ("Policy Library [{0}] does not exist on this tenant." -f $LibraryId)
            Write-Verbose $msg
            return (New-Object DPXCEException -ArgumentList $msg)
        }# if the endpoint returned nothing

        $library = [DpxPolicyLibrary]::new($result)

        # verify the pinned library belongs to the requested enforcement point family
        if ($library.ActionId -ne $ExpectedActionId)
        {
            $msg = ("Policy Library [{0}] is action [{1}], not [{2}]; it is not the [{3}] library." -f $library.Id, $library.ActionId, $ExpectedActionId, $Label)
            Write-Verbose $msg
            return (New-Object DPXCEException -ArgumentList $msg)
        }# if the library's actionId does not match

        Write-Verbose ("Pinned Policy Library [{0}] verified as [{1}]." -f $library.Id, $Label)
        return $library
    }# if a library id was pinned

    # Walk the catalog. The list submits each page to the async queue, so every page call
    # goes through Invoke-DpxPolicyAPI, which resolves the envelope to { items, totalCount }
    # and lets the walk stop on a short page or past totalCount. Both the single-match and
    # the error context (any same-action User-level candidates) are collected in one pass.
    $matched = New-Object System.Collections.Generic.List[object]
    $actionCandidates = New-Object System.Collections.Generic.List[object]
    $page = 1
    do
    {
        $data = Invoke-DpxPolicyAPI -APICall ("api/PolicyLibrary/list?Page={0}&PageSize=100" -f $page) -Method GET

        # surface an API error object instead of looping on it
        if ($data -is [DPXCEException])
        {
            return $data
        }# if the call returned an error envelope

        # anything null or not a pageable result means the walk is done
        if ($null -eq $data)
        {
            break
        }# if the endpoint returned nothing

        $rows = @($data.items)
        $total = $data.totalCount

        foreach ($row in $rows)
        {
            $library = [DpxPolicyLibrary]::new($row)

            # only User-level libraries hold the access-policy enforcement points
            if ($library.Level -ne 'User')
            {
                continue
            }# if not a User-level library

            # remember same-action candidates for the error context before the exact-name
            # match, so a failed match reports what IS available on the tenant
            if ($library.ActionId -eq $ExpectedActionId)
            {
                $actionCandidates.Add($library)
            }# if the action id matches

            # the primary key: the exact localization key (Name)
            if (-not [System.String]::Equals($library.Name, $ExpectedName, [System.StringComparison]::OrdinalIgnoreCase))
            {
                continue
            }# if the name key does not match

            # sanity check: the name key must map to the expected action
            if ($library.ActionId -ne $ExpectedActionId)
            {
                $msg = ("Policy Library [{0}] matches the name key [{1}] but is action [{2}], not [{3}]. Review the catalog on this tenant." -f $library.Id, $ExpectedName, $library.ActionId, $ExpectedActionId)
                Write-Verbose $msg
                return (New-Object DPXCEException -ArgumentList $msg)
            }# if the action id does not match

            $matched.Add($library)
        }# foreach entry

        Write-Verbose ("Library list page [{0}] returned [{1}] row(s); totalCount [{2}]." -f $page, $rows.Count, $total)

        # stop on a short page (no more data) or once we've walked past what totalCount reports
        if ($rows.Count -lt 100)
        {
            break
        }# if short page
        if (($null -ne $total) -and (($page * 100) -ge $total)) { break }
        $page += 1
    } while ($true)

    # exactly one survivor: return it
    if ($matched.Count -eq 1)
    {
        Write-Verbose ("Resolved Policy Library [{0}] ([{1}])." -f $matched[0].Id, $matched[0].DisplayName)
        return $matched[0]
    }# if exactly one candidate

    # zero or multiple survivors: fail loudly. The error lists every User-level library with
    # the expected action so the tenant's available enforcement points are visible, and
    # suggests the -LibraryId override.
    $candidateList = New-Object System.Collections.Generic.List[string]
    foreach ($candidate in $actionCandidates)
    {
        $candidateList.Add(("{0} ({1}) [{2}]" -f $candidate.Id, $candidate.DisplayName, $candidate.ActionId))
    }# foreach candidate

    if ($matched.Count -eq 0)
    {
        $msg = ("No User-level Policy Library matches the name key [{0}] for a [{1}] policy (expected action [{2}]). Available User-level libraries with that action: {3}. Pass -LibraryId to select the library explicitly." -f $ExpectedName, $Label, $ExpectedActionId, ($candidateList -join '; '))
        Write-Verbose $msg
        return (New-Object DPXCEException -ArgumentList $msg)
    }# if no candidate matched

    $msg = ("[{0}] User-level Policy Libraries match the name key [{1}] for a [{2}] policy. This should be unique; review the catalog or pass -LibraryId." -f $matched.Count, $ExpectedName, $Label)
    Write-Verbose $msg
    return (New-Object DPXCEException -ArgumentList $msg)
}# function Resolve-DpxPolicyLibrary
###########
#endregion
###########
