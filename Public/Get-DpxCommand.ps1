###########
#region ### Get-DpxCommand # CMDLETDESCRIPTION : Gets Command objects from the Platform Policy Services surface :
###########
function Get-DpxCommand
{
    <#
    .SYNOPSIS
    Get Delinea Platform Policy Services commands.

    .DESCRIPTION
    This cmdlet provides an easy way to get Delinea Platform Policy Services commands - it calls the
    policy-services api/Command surface. With no parameters it returns every command, walking the search
    endpoint page by page; use -Id to get specific commands by id, or -Name / -OperatingSystem /
    -ExpressionType / -MatchPathType / -RunAsType / -Owner to filter.

    The search endpoint uses the Sieve paging model (page / pageSize / filters / sorts). -Take is the
    page size and -Page is the first page the auto-page walk starts from (default 1, i.e. every page).
    -OperatingSystem, -ExpressionType, -MatchPathType, -RunAsType, and -Owner filter server-side as
    Sieve equality filters; -Name filters client-side on the returned commands.

    -Id accepts one or more ids and resolves each by a single api/Command/{id} GET. This cmdlet also
    accepts pipeline input of DpxCommandGroup objects (for example from Get-DpxCommandGroup); each
    group's CommandIds are collected - deduplicated across every source - and resolved the same way.
    The ById path therefore makes one by-id call per unique command id.

    Each result is a DpxCommand object (PSTypeName 'Delinea.Platform.PolicyServices.Command') carrying
    the command id, name, description, operating system, expression and match path settings, ownership,
    origin library, run-as settings, and audit fields. The by-id resolution additionally surfaces the
    groups the command belongs to (GroupIds); search rows carry none.

    .INPUTS
    DpxCommandGroup
    You can pipe DpxCommandGroup objects (for example from Get-DpxCommandGroup) to this cmdlet; each
    group's CommandIds are collected and resolved by id.

    .OUTPUTS
    `DpxCommand`
    One or more DpxCommand objects: a single one when -Id names one id, or one per unique id across the
    bound ids and piped groups.

    .EXAMPLE
    ```powershell
    Get-DpxCommand
    ```
    This will get all commands in the connected Platform instance (auto-paged).

    .EXAMPLE
    ```powershell
    Get-DpxCommand -Id 56f0b06b-a20d-44af-9743-14a6fd32fa10, 5ae0fa48-792b-4077-88b1-b6fa309108f5
    ```
    This will get the two commands with those ids in a single invocation (one by-id call per id).

    .EXAMPLE
    ```powershell
    Get-DpxCommandGroup -Name TestCommandGroup | Get-DpxCommand
    ```
    This will get every command in the TestCommandGroup command group, resolving each of the group's
    CommandIds by id.

    .EXAMPLE
    ```powershell
    Get-DpxCommand -OperatingSystem Linux -RunAsType Root -SortBy @('name','-updated')
    ```
    This will get every Linux command that runs as root, sorted by name ascending then updated descending.

    .EXAMPLE
    ```powershell
    Get-DpxCommand -Name sudo
    ```
    This will get every command whose name contains "sudo" (case-insensitive, client-side).

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-23
    - Version: 1.3.3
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
        # Id(s) of the commands to get (ById set). One by-id call is made per unique id.
        [Parameter(ParameterSetName = 'ById', Position = 0)]
        [System.String[]]$Id,

        # Command group(s) whose commands to get (ById set). Accepts pipeline input, e.g. the output
        # of Get-DpxCommandGroup; each group's CommandIds are resolved by id.
        [Parameter(ParameterSetName = 'ById', ValueFromPipeline = $true)]
        [DpxCommandGroup[]]$CommandGroup,

        # Filter commands by a case-insensitive contains match on the name (client-side).
        [Parameter(ParameterSetName = 'Search')]
        [System.String]$Name,

        # Filter commands by their operating system (Linux or Windows). Filtered server-side.
        [Parameter(ParameterSetName = 'Search')]
        [ValidateSet('Linux', 'Windows')]
        [System.String]$OperatingSystem,

        # Filter commands by their expression type (Glob or Regex). Filtered server-side.
        [Parameter(ParameterSetName = 'Search')]
        [ValidateSet('Glob', 'Regex')]
        [System.String]$ExpressionType,

        # Filter commands by their match path type. Filtered server-side.
        [Parameter(ParameterSetName = 'Search')]
        [ValidateSet('StandardSystem', 'SpecifyMatch', 'StandardUser', 'SystemSearch')]
        [System.String]$MatchPathType,

        # Filter commands by their run-as type. Filtered server-side.
        [Parameter(ParameterSetName = 'Search')]
        [ValidateSet('Root', 'SpecifyUser', 'SpecifyGroup', 'LocalUser', 'LocalGroup', 'ActiveDirectoryUser', 'ActiveDirectoryGroup')]
        [System.String]$RunAsType,

        # Filter commands by their owner (User or Platform). Filtered server-side.
        [Parameter(ParameterSetName = 'Search')]
        [ValidateSet('User', 'Platform')]
        [System.String]$Owner,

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

    begin
    {
        Write-Verbose ("Get-DpxCommand invoked. Parameter set [{0}]." -f $PSCmdlet.ParameterSetName)

        # ById collects ids from -Id and piped -CommandGroup objects. Pipeline input is delivered one
        # record per process invocation, so the ids accumulate here and resolve once in the end block.
        $ids = New-Object System.Collections.Generic.List[string]
    }# begin

    process
    {
        # ById: collect the ids to resolve. A directly bound -Id is present in PSBoundParameters; a
        # pipeline-bound -CommandGroup is not, so it is detected by value (the array holds the single
        # group each process invocation was called with).
        if ($PSCmdlet.ParameterSetName -eq 'ById')
        {
            if ($PSBoundParameters.ContainsKey('Id'))
            {
                foreach ($id in $Id)
                {
                    $ids.Add($id)
                }
            }# if -Id was bound

            if ($null -ne $CommandGroup)
            {
                foreach ($group in $CommandGroup)
                {
                    # a group without enriched membership (e.g. zero commands) contributes nothing
                    if ($null -eq $group.CommandIds)
                    {
                        continue
                    }# if the group has no command membership
                    foreach ($CommandId in $group.CommandIds)
                    {
                        $ids.Add($CommandId)
                    }
                }# foreach piped group
            }# if pipeline input arrived
            return
        }# ById collection

        # Search: build the server-side Sieve equality filters once (operatingSystem, expressionType,
        # matchPathType, runAsType, owner), walk every matching page and collect the commands. -Name is
        # applied client-side afterwards because names are not reliably filterable server-side on this
        # surface (the policy display-name finding). No pipeline input reaches the Search set, so this
        # block runs exactly once.
        $filters = @()
        if ($OperatingSystem)
        {
            $filters += ("operatingSystem=={0}" -f $OperatingSystem)
        }
        if ($ExpressionType)
        {
            $filters += ("expressionType=={0}" -f $ExpressionType)
        }
        if ($MatchPathType)
        {
            $filters += ("matchPathType=={0}" -f $MatchPathType)
        }
        if ($RunAsType)
        {
            $filters += ("runAsType=={0}" -f $RunAsType)
        }
        if ($Owner)
        {
            $filters += ("owner=={0}" -f $Owner)
        }

        $commands = New-Object System.Collections.Generic.List[object]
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

            $data = Invoke-DpxPolicyAPI -APICall 'api/Command/search' -Method POST -Body ($body | ConvertTo-Json -Depth 6)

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

            # command search wraps the collection as { items: [...], totalCount: N }, not a bare array
            $rows = @($data.items)
            $total = $data.totalCount

            foreach ($row in $rows)
            {
                $commands.Add([DpxCommand]::new($row))
            }# foreach returned command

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
        # auto-page walk, never inside the paging loop, so the filter sees every collected command.
        $filterName = $PSBoundParameters.ContainsKey('Name')
        if ($filterName)
        {
            $matched = New-Object System.Collections.Generic.List[object]
            foreach ($command in $commands)
            {
                if ($null -ne $command.Name -and $command.Name.ToLower().Contains($Name.ToLower()))
                {
                    $matched.Add($command)
                }
            }# foreach over the collected commands
            $commands = $matched
        }# if -Name is bound

        # emit the collected (and any -Name-filtered) commands
        foreach ($command in $commands)
        {
            $command
        }# emit each command
    }# process

    end
    {
        # the Search set resolves entirely inside process; only ById has work left to do here
        if ($PSCmdlet.ParameterSetName -ne 'ById')
        {
            return
        }# if not ById

        # resolve every unique id in first-seen order (a command shared across groups resolves once)
        $uniqueIds = @($ids | Select-Object -Unique)
        Write-Verbose ("Resolving [{0}] unique command id(s) by id." -f $uniqueIds.Count)

        $commands = New-Object System.Collections.Generic.List[object]
        foreach ($id in $uniqueIds)
        {
            $result = Invoke-DpxPolicyAPI -APICall ("api/Command/{0}" -f $id) -Method GET

            # surface an API error object instead of silently skipping a failing id
            if ($result -is [DPXCEException])
            {
                return $result
            }# if the call returned an error envelope

            # a null result means the id does not exist on the tenant; skip it
            if ($null -eq $result)
            {
                continue
            }# if the endpoint returned nothing

            $commands.Add([DpxCommand]::new($result))
        }# foreach unique id

        # emit each resolved command
        foreach ($command in $commands)
        {
            $command
        }# emit each command
    }# end
}# function Get-DpxCommand
###########
#endregion
###########
