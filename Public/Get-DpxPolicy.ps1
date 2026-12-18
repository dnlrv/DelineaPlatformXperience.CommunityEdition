###########
#region ### Get-DpxPolicy # CMDLETDESCRIPTION : Gets Policy objects from the Platform Policy Services surface :
###########
function Get-DpxPolicy
{
    <#
    .SYNOPSIS
    Get Delinea Platform Policy Services policies.

    .DESCRIPTION
    This cmdlet provides an easy way to get Delinea Platform Policy Services policies - it calls the
    policy-services api/Policy surface. With no parameters it returns every policy, walking the search
    endpoint page by page; use -Id to get a single policy, or -Name / -EnforcementPoint / -Status / -Level
    to filter.

    The search endpoint uses the Sieve paging model (page / pageSize / filters / sorts). -Take is the page
    size and -Page is the first page the auto-page walk starts from (default 1, i.e. every page). -Status
    and -Level filter server-side (verified on the live tenant). -Name and -EnforcementPoint filter
    client-side on the returned objects, because the tenant does not filter on the display name or the
    enforcement point server-side.

    Each result is a DpxPolicy object (PSTypeName 'Delinea.Platform.PolicyServices.Policy') carrying the
    policy id, name, status, level, enforcement point, the subject/target section maps, and deployment
    errors.

    .INPUTS
    None
    You can't pipe objects into this cmdlet.

    .OUTPUTS
    `DpxPolicy`
    A single DpxPolicy when -Id is used, or one or more when searching (including no parameters).

    .EXAMPLE
    ```powershell
    Get-DpxPolicy
    ```
    This will get all policies in the connected Platform instance (auto-paged).

    .EXAMPLE
    ```powershell
    Get-DpxPolicy -Id 12345678-1234-1234-1234-1234567890ab
    ```
    This will get the single policy with that Id.

    .EXAMPLE
    ```powershell
    Get-DpxPolicy -Status Active -Level Platform -SortBy @('name','-updated')
    ```
    This will get every Active Platform-level policy, sorted by name ascending then updated descending.

    .EXAMPLE
    ```powershell
    Get-DpxPolicy -Name Audit
    ```
    This will get every policy whose display name contains "Audit" (case-insensitive, client-side).

    .EXAMPLE
    ```powershell
    Get-DpxPolicy -EnforcementPoint Agent
    ```
    This will get every policy whose enforcement point contains "Agent" (case-insensitive, client-side):
    both the PrivilegeControlAgent and PlatformAgent policies, excluding policies with no enforcement point.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-12
    - Version: 1.3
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
        # Id of the policy to get (ById set).
        [Parameter(Mandatory = $true, ParameterSetName = 'ById', Position = 0)]
        [System.String]$Id,

        # Filter policies by a case-insensitive contains match on the display name (client-side).
        [Parameter(ParameterSetName = 'Search')]
        [System.String]$Name,

        # Filter policies by a case-insensitive contains match on the enforcement point (client-side).
        [Parameter(ParameterSetName = 'Search')]
        [System.String]$EnforcementPoint,

        # Filter policies by their PolicyStatus (Active or Disabled). Filtered server-side.
        [Parameter(ParameterSetName = 'Search')]
        [ValidateSet('Active', 'Disabled')]
        [System.String]$Status,

        # Filter policies by their level (User or Platform). Filtered server-side.
        [Parameter(ParameterSetName = 'Search')]
        [ValidateSet('User', 'Platform')]
        [System.String]$Level,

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

    Write-Verbose ("Get-DpxPolicy invoked. Parameter set [{0}]." -f $PSCmdlet.ParameterSetName)

    # ById: GET the single policy, unwrap the data, wrap in DpxPolicy
    if ($PSCmdlet.ParameterSetName -eq 'ById')
    {
        $result = Invoke-DpxPolicyAPI -APICall ("api/Policy/{0}" -f $Id) -Method GET

        # surface an API error object instead of silently building an empty policy
        if ($result -is [DPXCEException])
        {
            return $result
        }# if the call returned an error envelope

        Write-Verbose ("Returning policy [{0}]." -f $Id)
        return ([DpxPolicy]::new($result))
    }# ById

    # Search: build the server-side Sieve filters once (status, level), walk every matching page and
    # collect the policies. -Name is applied client-side afterwards because the tenant does not filter
    # on the display name server-side (every name filter returns an empty set on the live tenant).
    $filters = @()
    if ($Status)
    {
        $filters += ("status=={0}" -f $Status)
    }
    if ($Level)
    {
        $filters += ("level=={0}" -f $Level)
    }

    $policies = New-Object System.Collections.Generic.List[object]
    $page = [System.Int32]$Page
    do
    {
        $body = @{
            page     = $page
            pageSize = $Take
        }
        if ($filters.Count -gt 0)
        {
            $body['filters'] = ($filters -join ',')
        }
        if ($SortBy)
        {
            $body['sorts'] = ($SortBy -join ',')
        }

        $data = Invoke-DpxPolicyAPI -APICall 'api/Policy/search' -Method POST -Body ($body | ConvertTo-Json -Depth 6)

        # surface an API error object instead of looping on it
        if ($data -is [DPXCEException])
        {
            return $data
        }# if the call returned an error envelope

        # policy search wraps the collection as { items: [...], totalCount: N }, not a bare array
        $rows = @($data.items)
        $total = $data.totalCount

        foreach ($row in $rows)
        {
            $policies.Add([DpxPolicy]::new($row))
        }# foreach returned policy

        Write-Verbose ("Search page [{0}] returned [{1}] row(s); totalCount [{2}]." -f $page, $rows.Count, $total)

        # stop on a short page (no more data) or once we've walked past what totalCount reports
        if ($rows.Count -lt $Take)
        {
            break
        }
        if (($null -ne $total) -and (($page * $Take) -ge $total)) { break }
        $page += 1
    } while ($true)

    # Client-side filters: -Name and -EnforcementPoint, both case-insensitive contains matches. The
    # tenant does not filter on the display name or the enforcement point server-side,
    # so both run here. A plain foreach (not Where-Object) keeps this as ordinary script execution
    # rather than a compiled pipeline scriptblock. Whichever are bound are AND-combined in one pass.
    $filterName = $PSBoundParameters.ContainsKey('Name')
    $filterEp   = $PSBoundParameters.ContainsKey('EnforcementPoint')
    if ($filterName -or $filterEp)
    {
        $matched = New-Object System.Collections.Generic.List[object]
        foreach ($policy in $policies)
        {
            $keep = $true
            if ($filterName -and ($null -eq $policy.Name -or -not $policy.Name.ToLower().Contains($Name.ToLower())))
            {
                $keep = $false
            }# if -Name does not match the display name
            if ($keep -and $filterEp -and ($null -eq $policy.EnforcementPoint -or -not $policy.EnforcementPoint.ToLower().Contains($EnforcementPoint.ToLower())))
            {
                $keep = $false
            }# if -EnforcementPoint does not contain the value (case-insensitive)
            if ($keep)
            {
                $matched.Add($policy)
            }
        }# foreach over the collected policies
        $policies = $matched
    }# if any client-side filter is bound

    # emit the collected (and any -Name-filtered) policies
    foreach ($policy in $policies)
    {
        $policy
    }# emit each policy
}# function Get-DpxPolicy
###########
#endregion
###########
