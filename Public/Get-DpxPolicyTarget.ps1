###########
#region ### Get-DpxPolicyTarget # CMDLETDESCRIPTION : Gets target assignments for a policy from the Platform Policy Services surface :
###########
function Get-DpxPolicyTarget
{
    <#
    .SYNOPSIS
    Get the target assignments (systems and collections) for a Platform Policy Services policy.

    .DESCRIPTION
    This cmdlet provides an easy way to get the targets assigned to a policy - it calls the Policy
    Services api/Policy/{policyId}/target endpoint. Each result is a DpxPolicyTarget object (PSTypeName
    'Delinea.Platform.PolicyServices.Instance') carrying the target's id, name, type (e.g. Server or
    Collection), domain, operating-system detail, and its enforcement status.

    Use -IncludeCollections to also return the target collections (groups of systems) alongside the
    individual instances. Use -Name to keep only the targets whose name (or FQDN) matches, so you can
    resolve a system to its Id without knowing it up front.

    The endpoint returns { items, totalCount } and supports Sieve paging. -Take is the page size and
    -Page is the first page the auto-page walk starts from (default 1, i.e. every page). -SortBy sorts the
    server results.

    .INPUTS
    DpxPolicy
    You can pipe Get-DpxPolicy output to this cmdlet; each policy's Id binds to -PolicyId by property name.

    .OUTPUTS
    `DpxPolicyTarget`
    One or more target assignments for the policy.

    .EXAMPLE
    ```powershell
    Get-DpxPolicyTarget -PolicyId 01e4f988-f3ef-41e0-b5cb-c20cc3e5810b
    ```
    This will get the target instances assigned to that policy.

    .EXAMPLE
    ```powershell
    Get-DpxPolicy -Name SuddenPolicy | Get-DpxPolicyTarget -Name CENTOS
    ```
    This will resolve the policy by name, then get its targets whose name or FQDN contains "CENTOS".

    .EXAMPLE
    ```powershell
    Get-DpxPolicyTarget -PolicyId 01e4f988-f3ef-41e0-b5cb-c20cc3e5810b -IncludeCollections
    ```
    This will get the target instances and collections assigned to that policy.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-13
    - Version: 1.2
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
        # Id of the policy whose target assignments to get (or piped from Get-DpxPolicy).
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipelineByPropertyName = $true,
            HelpMessage = "Id of the policy whose target assignments to get.")]
        [Alias('Id')]
        [System.String]$PolicyId,

        # Include target collections (groups of systems) in the results.
        [Parameter(Mandatory = $false, HelpMessage = "Include target collections in the results.")]
        [Switch]$IncludeCollections,

        # Keep only targets whose name (or FQDN) matches (client-side filter).
        [Parameter(Mandatory = $false, HelpMessage = "Filter targets by a name match.")]
        [System.String]$Name,

        # Match -Name exactly instead of a case-insensitive contains match.
        [Parameter(Mandatory = $false, HelpMessage = "Match the name exactly instead of a contains match.")]
        [Switch]$ExactMatch,

        # Sieve property names to sort the server results by; prefix with '-' for descending.
        [Parameter(Mandatory = $false, HelpMessage = "Sort the server results by these Sieve property names.")]
        [System.String[]]$SortBy,

        # Page size for the walk.
        [Parameter(Mandatory = $false, HelpMessage = "Page size for the walk.")]
        [System.Int32][ValidateRange(1, [System.Int32]::MaxValue)]$Take = 100,

        # First page the auto-page walk starts from.
        [Parameter(Mandatory = $false, HelpMessage = "First page the auto-page walk starts from.")]
        [System.Int32][ValidateRange(1, [System.Int32]::MaxValue)]$Page = 1
    )

    process
    {
        Write-Verbose ("Get-DpxPolicyTarget invoked. PolicyId=[{0}] IncludeCollections=[{1}] Name=[{2}] ExactMatch=[{3}]." -f $PolicyId, $IncludeCollections, $Name, $ExactMatch)

        # GET the target assignments for this policy, walking every page. includeCollections adds target
        # collections (groups of systems) to the returned instances when -IncludeCollections is set. These
        # are GET query params, never a POST body.
        $targets = New-Object System.Collections.Generic.List[object]
        $page = [System.Int32]$Page
        do
        {
            $query = @{
                page     = $page
                pageSize = $Take
            }
            if ($IncludeCollections)
            {
                $query['includeCollections'] = 'true'
            }
            if ($SortBy)
            {
                $query['sorts'] = ($SortBy -join ',')
            }

            $apicall = 'api/Policy/{0}/target' -f $PolicyId
            if ($query.Count -gt 0)
            {
                $apicall += '?' + (($query.GetEnumerator() | ForEach-Object { "{0}={1}" -f $_.Key, $_.Value }) -join '&')
            }# if any query params

            $data = Invoke-DpxPolicyAPI -APICall $apicall -Method GET

            # surface an API error object instead of looping on it
            if ($data -is [DPXCEException])
            {
                return $data
            }# if the call returned an error envelope

            # the endpoint wraps the collection as { items: [...], totalCount: N }
            $rows = @($data.items)
            $total = $data.totalCount

            foreach ($row in $rows)
            {
                $targets.Add([DpxPolicyTarget]::new($row))
            }# foreach returned target

            Write-Verbose ("Target page [{0}] returned [{1}] row(s); totalCount [{2}]." -f $page, $rows.Count, $total)

            # stop on a short page (no more data) or once we've walked past what totalCount reports
            if ($rows.Count -lt $Take)
            {
                break
            }
            if (($null -ne $total) -and (($page * $Take) -ge $total)) { break }
            $page += 1
        } while ($true)

        # Client-side -Name filter: case-insensitive contains (or exact with -ExactMatch) against the target
        # name and its constructed FQDN (name.domain), so both "CENTOS1001" and "CENTOS1001.example.com" match.
        # A plain foreach (not Where-Object) keeps this as ordinary script execution rather than a compiled
        # pipeline scriptblock.
        if ($PSBoundParameters.ContainsKey('Name'))
        {
            $needle = $Name.ToLower()
            $exact  = $ExactMatch.IsPresent
            $matched = New-Object System.Collections.Generic.List[object]
            foreach ($target in $targets)
            {
                # build the candidate strings to match: the name, plus the FQDN when a domain is present
                $candidates = @($target.Name)
                if ($target.Domain)
                {
                    $candidates += ("{0}.{1}" -f $target.Name, $target.Domain)
                }

                $keep = $false
                foreach ($cand in $candidates)
                {
                    if ($null -eq $cand)
                    {
                        continue
                    }
                    $cand = $cand.ToLower()
                    if (($exact -and $cand -eq $needle) -or (-not $exact -and $cand.Contains($needle)))
                    {
                        $keep = $true
                        break
                    }# if this candidate matches -Name
                }# foreach candidate
                if ($keep)
                {
                    $matched.Add($target)
                }
            }# foreach returned target
            $targets = $matched
        }# if -Name is bound

        foreach ($target in $targets)
        {
            $target
        }# emit each target
    }# process
}# function Get-DpxPolicyTarget
###########
#endregion
###########
