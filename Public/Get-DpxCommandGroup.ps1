###########
#region ### Get-DpxCommandGroup # CMDLETDESCRIPTION : Gets Command Group objects from the Platform Policy Services surface :
###########
function Get-DpxCommandGroup
{
    <#
    .SYNOPSIS
    Get Delinea Platform Policy Services command groups.

    .DESCRIPTION
    This cmdlet provides an easy way to get Delinea Platform Policy Services command groups - it calls
    the policy-services api/CommandGroup surface. With no parameters it returns every command group,
    walking the search endpoint page by page; use -Id to get a single command group, or -Name to filter.

    The search endpoint uses the Sieve paging model (page / pageSize / filters / sorts), and every page
    call goes through the module's async envelope resolver, which resolves the response to
    { items, totalCount }. -Take is the page size and -Page is the first page the auto-page walk starts
    from (default 1, i.e. every page). -Name filters client-side on the returned groups.

    Each result is a DpxCommandGroup object (PSTypeName 'Delinea.Platform.PolicyServices.CommandGroup')
    carrying the group id, name, description, audit fields, and the counts of commands and policies the
    group is used by. For groups that contain commands, the command ids and policy ids that make up the
    group are also populated (CommandIds and PolicyIds): the list endpoint only reports the counts, so
    this cmdlet resolves membership with one by-id call per populated group, and that by-id result
    carries both arrays in the same call.

    .INPUTS
    None
    You can't pipe objects into this cmdlet.

    .OUTPUTS
    `DpxCommandGroup`
    A single DpxCommandGroup when -Id is used, or one or more when searching (including no parameters). With -IdOnly, one System.String per group carrying just the id.

    .EXAMPLE
    ```powershell
    Get-DpxCommandGroup
    ```
    This will get all command groups in the connected Platform instance (auto-paged).

    .EXAMPLE
    ```powershell
    Get-DpxCommandGroup -Id 12345678-1234-1234-1234-1234567890ab
    ```
    This will get the single command group with that Id, including the commands and policies that use it.

    .EXAMPLE
    ```powershell
    Get-DpxCommandGroup -Name sudo -IdOnly
    ```
    This will get the ids of every command group whose name contains "sudo" (case-insensitive, client-side), skipping the per-group membership round trips.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-23
    - Version: 1.4.0
    - Prerequisites: An active $DPXCEConnection
    - Permissions: Depends on the target endpoint.

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding(DefaultParameterSetName = 'Search')]
    param
    (
        # Id of the command group to get (ById set).
        [Parameter(Mandatory = $true, ParameterSetName = 'ById', Position = 0)]
        [System.String]$Id,

        # Filter command groups by a case-insensitive contains match on the name (client-side).
        [Parameter(ParameterSetName = 'Search')]
        [System.String]$Name,

        # Return only the command group id instead of the DpxCommandGroup object. With this
        # switch the membership enrichment round trips are skipped entirely - the id comes
        # straight from the search rows.
        [Parameter(Mandatory = $false, HelpMessage = "Emit only the command group id.")]
        [Switch]$IdOnly,

        # Sort the search results by these Sieve property names; prefix with '-' for descending.
        [Parameter(ParameterSetName = 'Search')]
        [System.String[]]$SortBy,

        # Page size for the search walk. Default 100.
        [Parameter(ParameterSetName = 'Search')]
        [System.Int32][ValidateRange(1, [System.Int32]::MaxValue)]$Take = 100,

        # First page the auto-page walk starts from. Default 1 (walk every page).
        [Parameter(ParameterSetName = 'Search')]
        [System.Int32][ValidateRange(1, [System.Int32]::MaxValue)]$Page = 1
    )

    Write-Verbose ("Get-DpxCommandGroup invoked. Parameter set [{0}]." -f $PSCmdlet.ParameterSetName)

    # ById: GET the single command group, resolve the async envelope, wrap in DpxCommandGroup
    if ($PSCmdlet.ParameterSetName -eq 'ById')
    {
        $result = Invoke-DpxPolicyAPI -APICall ("api/CommandGroup/{0}" -f $Id) -Method GET

        # surface an API error object instead of silently building an empty group
        if ($result -is [DPXCEException])
        {
            return $result
        }# if the call returned an error envelope

        # a null result means the id does not exist on the tenant; note @($null) has one element
        if ($null -eq $result)
        {
            return
        }# if the endpoint returned nothing

        Write-Verbose ("Returning command group [{0}]." -f $Id)
        if ($IdOnly)
        {
            # the by-id payload wraps the entity as { commandGroup: { id, ... }, policyIds,
            # commandIds }, so the id rides on commandGroup.id, not at the top level
            $groupId = $null
            if ($null -ne $result.commandGroup)
            {
                $groupId = [System.String]$result.commandGroup.id
            }# if the by-id payload carries the wrapped command group
            return $groupId
        }# if only the command group id is requested
        return ([DpxCommandGroup]::new($result))
    }# ById

    # Search: walk every page and collect the groups. -Name is applied client-side afterwards because
    # names are not reliably filterable server-side on this surface (the policy display-name finding).
    $groups = New-Object System.Collections.Generic.List[object]
    $page = [System.Int32]$Page
    do
    {
        $body = @{
            page     = $page
            pageSize = $Take
        }
        if ($SortBy)
        {
            $body['sorts'] = ($SortBy -join ',')
        }

        $data = Invoke-DpxPolicyAPI -APICall 'api/CommandGroup/search' -Method POST -Body ($body | ConvertTo-Json -Depth 6)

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

        # command group search wraps the collection as { items: [...], totalCount: N }, not a bare array
        $rows = @($data.items)
        $total = $data.totalCount

        foreach ($row in $rows)
        {
            $groups.Add([DpxCommandGroup]::new($row))
        }# foreach returned group

        Write-Verbose ("Search page [{0}] returned [{1}] row(s); totalCount [{2}]." -f $page, $rows.Count, $total)

        # stop on a short page (no more data) or once we've walked past what totalCount reports
        if ($rows.Count -lt $Take)
        {
            break
        }# if short page
        if (($null -ne $total) -and (($page * $Take) -ge $total)) { break }
        $page += 1
    } while ($true)

    # Client-side -Name filter, a case-insensitive contains match. This runs only after the full
    # auto-page walk, never inside the paging loop, so the filter sees every collected group.
    $filterName = $PSBoundParameters.ContainsKey('Name')
    if ($filterName)
    {
        $matched = New-Object System.Collections.Generic.List[object]
        foreach ($group in $groups)
        {
            if ($null -ne $group.Name -and $group.Name.ToLower().Contains($Name.ToLower()))
            {
                $matched.Add($group)
            }
        }# foreach over the collected groups
        $groups = $matched
    }# if -Name is bound

    # Membership enrichment: the list endpoint only reports the counts, so resolve the command and
    # policy membership for every populated group through the by-id endpoint - one extra GET per group
    # that contains commands. Runs after the -Name filter so filtered-out groups cost no calls, and
    # groups with zero commands skip the round trip entirely. -IdOnly skips this entirely: the caller
    # only wants ids, which the search rows already carry, so the N+1 round trips are pure waste.
    if (-not $IdOnly)
    {
        foreach ($group in $groups)
        {
            # a zero count means there is no membership to resolve; skip the by-id round trip
            if ($group.CommandsCount -le 0)
            {
                continue
            }# if the group carries no commands

            Write-Verbose ("Resolving membership for command group [{0}] ([{1}] commands)." -f $group.Id, $group.CommandsCount)
            $detail = Invoke-DpxPolicyAPI -APICall ("api/CommandGroup/{0}" -f $group.Id) -Method GET

            # surface an API error object instead of continuing with a silently incomplete result
            if ($detail -is [DPXCEException])
            {
                return $detail
            }# if the by-id call returned an error envelope

            # a null result means the detail is unavailable; keep the group as the list row reported it
            if ($null -eq $detail)
            {
                continue
            }# if the endpoint returned nothing

            # the by-id payload is { commandGroup, policyIds, commandIds }; copy the membership arrays onto
            # the already-built group object (plain ids only, never nested Command objects)
            if ($null -ne $detail.commandIds)
            {
                $group.CommandIds = @($detail.commandIds)
            }# if the detail carries command membership
            if ($null -ne $detail.policyIds)
            {
                $group.PolicyIds = @($detail.policyIds)
            }# if the detail carries policy membership
        }# foreach group to enrich
    }# if membership enrichment is requested (not -IdOnly)

    # emit the collected (and any -Name-filtered) command groups, or just their ids
    foreach ($group in $groups)
    {
        if ($IdOnly)
        {
            $group.Id
        }# if only the command group id is requested
        else
        {
            $group
        }# if the full command group is requested
    }# emit each group
}# function Get-DpxCommandGroup
###########
#endregion
###########
