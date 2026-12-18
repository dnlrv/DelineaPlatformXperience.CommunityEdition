###########
#region ### Get-DpxSubject # CMDLETDESCRIPTION : Gets direct subjects from the Platform Policy Services surface :
###########
function Get-DpxSubject
{
    <#
    .SYNOPSIS
    Get the direct subjects (users and groups) assigned policies on the Platform Policy Services surface.

    .DESCRIPTION
    This cmdlet provides an easy way to get the direct subjects assigned policies - it calls the
    policy-services api/Subject/direct endpoint. Each result is a DpxSubject object (PSTypeName
    'Delinea.Platform.PolicyServices.Subject') carrying the subject's id, name, domain, type, subtype,
    the groups it belongs to, and the policies assigned to it.

    With no parameters this returns every subject, walking the endpoint page by page. Use -PolicyId to keep
    only the subjects assigned to that policy, or -Name to keep only subjects whose name matches. The Policy
    Services surface has no "subjects for a policy" or "subjects by name" server-side filter we can rely on,
    so -PolicyId and -Name are both applied client-side against the returned objects.

    The endpoint uses the Sieve paging model (page / pageSize / filters / sorts). -Take is the page size
    and -Page is the first page the auto-page walk starts from (default 1, i.e. every page). -SortBy sorts
    the server results.

    .INPUTS
    DpxPolicy
    You can pipe Get-DpxPolicy output to this cmdlet; each policy's Id binds to -PolicyId by property name.

    .OUTPUTS
    `DpxSubject`
    One or more subjects, filtered by -PolicyId and/or -Name when supplied.

    .EXAMPLE
    ```powershell
    Get-DpxSubject
    ```
    This will get every direct subject in the connected Platform instance (auto-paged), with their related policies.

    .EXAMPLE
    ```powershell
    Get-DpxPolicy -Name SuddenPolicy | Get-DpxSubject
    ```
    This will resolve the policy by name, then get the subjects assigned to it.

    .EXAMPLE
    ```powershell
    Get-DpxSubject -PolicyId 01e4f988-f3ef-41e0-b5cb-c20cc3e5810b
    ```
    This will get only the subjects assigned to that policy.

    .EXAMPLE
    ```powershell
    Get-DpxSubject -Name drivera
    ```
    This will get every subject whose name contains "drivera" (case-insensitive), so you can resolve a principal to its Id.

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
        # Keep only subjects assigned to this policy Id (client-side filter; or piped from Get-DpxPolicy).
        [Parameter(Mandatory = $false, ValueFromPipelineByPropertyName = $true,
            HelpMessage = "Return only subjects assigned to this policy Id.")]
        [Alias('Id')]
        [System.String]$PolicyId,

        # Keep only subjects whose name matches (client-side filter).
        [Parameter(Mandatory = $false, HelpMessage = "Filter subjects by a name match.")]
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
        Write-Verbose ("Get-DpxSubject invoked. PolicyId=[{0}] Name=[{1}] ExactMatch=[{2}]." -f $PolicyId, $Name, $ExactMatch)

        # The endpoint returns { items, totalCount } and supports Sieve paging; walk every page and collect.
        # includePolicies=true so each subject carries its related policies (needed for -PolicyId and for
        # showing which policies a subject is on). These are GET query params, never a POST body.
        $subjects = New-Object System.Collections.Generic.List[object]
        $page = [System.Int32]$Page
        do
        {
            $query = @{
                page            = $page
                pageSize        = $Take
                includePolicies = 'true'
            }
            if ($SortBy)
            {
                $query['sorts'] = ($SortBy -join ',')
            }

            $apicall = 'api/Subject/direct'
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
                $subjects.Add([DpxSubject]::new($row))
            }# foreach returned subject

            Write-Verbose ("Subject page [{0}] returned [{1}] row(s); totalCount [{2}]." -f $page, $rows.Count, $total)

            # stop on a short page (no more data) or once we've walked past what totalCount reports
            if ($rows.Count -lt $Take)
            {
                break
            }
            if (($null -ne $total) -and (($page * $Take) -ge $total)) { break }
            $page += 1
        } while ($true)

        # Client-side filters: -Name (contains or exact) and -PolicyId. The tenant does not offer a reliable
        # server-side "subjects by name" or "subjects for a policy" filter, so both run here. Whichever are
        # bound are AND-combined in one pass. A plain foreach (not Where-Object) keeps this as ordinary script
        # execution rather than a compiled pipeline scriptblock.
        $filterName   = $PSBoundParameters.ContainsKey('Name')
        $filterPolicy = $PSBoundParameters.ContainsKey('PolicyId')
        if ($filterName -or $filterPolicy)
        {
            $needleName   = $Name.ToLower()
            $needlePolicy = $PolicyId.ToLower()
            $exact        = $ExactMatch.IsPresent
            $matched = New-Object System.Collections.Generic.List[object]
            foreach ($subject in $subjects)
            {
                $keep = $true

                if ($filterName)
                {
                    $nm = $subject.Name
                    # contains: name must include the needle; exact: name must equal it (both case-insensitive)
                    if ($null -eq $nm -or ($exact -and $nm.ToLower() -ne $needleName) -or (-not $exact -and -not $nm.ToLower().Contains($needleName)))
                    {
                        $keep = $false
                    }# if -Name does not match the subject name
                }# if -Name is bound

                if ($keep -and $filterPolicy)
                {
                    # keep only subjects whose related policies include the target policy Id
                    $hit = $false
                    foreach ($pol in @($subject.Policies))
                    {
                        if ($null -ne $pol -and $null -ne $pol.id -and $pol.id.ToLower() -eq $needlePolicy)
                        {
                            $hit = $true
                            break
                        }# if this subject is assigned the target policy
                    }# foreach related policy
                    if (-not $hit)
                    {
                        $keep = $false
                    }
                }# if -PolicyId is bound

                if ($keep)
                {
                    $matched.Add($subject)
                }
            }# foreach subject
            $subjects = $matched
        }# if any client-side filter is bound

        foreach ($subject in $subjects)
        {
            $subject
        }# emit each subject
    }# process
}# function Get-DpxSubject
###########
#endregion
###########
