###########
#region ### Get-DpxPolicyLibrary # CMDLETDESCRIPTION : Gets Policy Library entries from the Platform Policy Services surface :
###########
function Get-DpxPolicyLibrary
{
    <#
    .SYNOPSIS
    Get the policy library (the policy types the Platform can create) on the connected instance.

    .DESCRIPTION
    This cmdlet provides an easy way to get the Delinea Platform Policy Services policy library entries - the library of policy types the Platform can create. It requires an existing, valid $DPXCEConnection to exist.

    With no parameters this cmdlet walks the api/PolicyLibrary/list endpoint page by page and returns every entry; each page is submitted to the async queue and returns an OperationId, so every page call goes through the module's async envelope resolver, which polls api/Status until the page resolves to { items, totalCount }. Use -PolicyLibraryId to get a single entry from the api/PolicyLibrary/{id} endpoint. The Platform exposes no name-based endpoint, so -Name filters client-side against each returned entry's raw name key or its derived display name.

    Each result is a DpxPolicyLibrary object (PSTypeName 'Delinea.Platform.PolicyServices.PolicyLibrary') carrying the entry id, action id, name, display name, description, labels, per-section configuration, lifecycle fields, and endpoint deployment flags. The Name field is the platform's localization key (for example plc.update-collection-policy-name); DisplayName is the title-cased English name the product UI shows for the default locale (Update Collection), derived from that key.

    .INPUTS
    None
    You can't pipe objects into this cmdlet.

    .OUTPUTS
    `DpxPolicyLibrary`
    A single DpxPolicyLibrary when -PolicyLibraryId is used, or one or more when listing (including no parameters).

    .EXAMPLE
    ```powershell
    Get-DpxPolicyLibrary
    ```
    This will get every policy library entry on the connected Platform instance (auto-paged).

    .EXAMPLE
    ```powershell
    Get-DpxPolicyLibrary -PolicyLibraryId 6e88d3f4-3a1d-4a2e-bb0e-9e5c8f57a9e0
    ```
    This will get the single policy library entry with that id.

    .EXAMPLE
    ```powershell
    Get-DpxPolicyLibrary -Name Audit
    ```
    This will get every policy library entry whose name contains "Audit" (case-insensitive, client-side).

    .EXAMPLE
    ```powershell
    Get-DpxPolicyLibrary -Take 50 -Page 2
    ```
    This will start the auto-page walk at page 2 with 50 entries per page instead of the default 100.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-23
    - Version: 1.3.2
    - Prerequisites: An active $DPXCEConnection
    - Permissions: Depends on the target endpoint.

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding(DefaultParameterSetName = 'All')]
    param
    (
        # Id of the policy library entry to get (ById set).
        [Parameter(Mandatory = $true, ParameterSetName = 'ById', Position = 0)]
        [Alias('Id')]
        [System.String]$PolicyLibraryId,

        # Filter policy library entries by a case-insensitive contains match on the name (client-side).
        [Parameter(ParameterSetName = 'All')]
        [System.String]$Name,

        # Page size for the list walk. Default 100.
        [Parameter(ParameterSetName = 'All')]
        [System.Int32][ValidateRange(1, [System.Int32]::MaxValue)]$Take = 100,

        # First page the auto-page walk starts from. Default 1 (walk every page).
        [Parameter(ParameterSetName = 'All')]
        [System.Int32][ValidateRange(1, [System.Int32]::MaxValue)]$Page = 1
    )

    Write-Verbose ("Get-DpxPolicyLibrary invoked. Parameter set [{0}]." -f $PSCmdlet.ParameterSetName)

    # ById: GET the single library entry, resolve the async envelope, wrap in DpxPolicyLibrary
    if ($PSCmdlet.ParameterSetName -eq 'ById')
    {
        $result = Invoke-DpxPolicyAPI -APICall ("api/PolicyLibrary/{0}" -f $PolicyLibraryId) -Method GET

        # surface an API error object instead of silently building an empty entry
        if ($result -is [DPXCEException])
        {
            return $result
        }# if the call returned an error envelope

        # a null result means the id does not exist on the tenant; note @($null) has one element
        if ($null -eq $result)
        {
            return
        }# if the endpoint returned nothing

        Write-Verbose ("Returning policy library entry [{0}]." -f $PolicyLibraryId)
        return ([DpxPolicyLibrary]::new($result))
    }# ById

    # All: walk the Sieve-paginated list endpoint page by page and collect the entries. The list submits
    # each page to the async queue, so every page call goes through Invoke-DpxPolicyAPI, which resolves the
    # envelope to { items, totalCount } and lets the walk stop on a short page or past totalCount.
    $entries = New-Object System.Collections.Generic.List[object]
    $page = [System.Int32]$Page
    do
    {
        $data = Invoke-DpxPolicyAPI -APICall ("api/PolicyLibrary/list?Page={0}&PageSize={1}" -f $page, $Take) -Method GET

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
            $entries.Add([DpxPolicyLibrary]::new($row))
        }# foreach returned entry

        Write-Verbose ("List page [{0}] returned [{1}] row(s); totalCount [{2}]." -f $page, $rows.Count, $total)

        # stop on a short page (no more data) or once we've walked past what totalCount reports
        if ($rows.Count -lt $Take)
        {
            break
        }# if short page
        if (($null -ne $total) -and (($page * $Take) -ge $total)) { break }
        $page += 1
    } while ($true)

    # Client-side -Name filter. The list endpoint exposes Sieve filters, but the established finding on the
    # live tenant is that name filters are not applied server-side for policies, so the filter runs here.
    # It matches the raw plc.* localization key OR the derived DisplayName, so both 'update-collection' and
    # 'update collection' find plc.update-collection-policy-name.
    $filterName = $PSBoundParameters.ContainsKey('Name')
    if ($filterName)
    {
        $needle = $Name.ToLower()
        $matched = New-Object System.Collections.Generic.List[object]
        foreach ($entry in $entries)
        {
            $rawMatch = ($null -ne $entry.Name -and $entry.Name.ToLower().Contains($needle))
            $dispMatch = ($null -ne $entry.DisplayName -and $entry.DisplayName.ToLower().Contains($needle))
            if (-not $rawMatch -and -not $dispMatch)
            {
                continue
            }# if neither the raw key nor the display name contains the filter value
            $matched.Add($entry)
        }# foreach collected entry
        $entries = $matched
    }# if -Name is bound

    # emit the collected (and any -Name-filtered) entries
    foreach ($entry in $entries)
    {
        $entry
    }# emit each entry
}# function Get-DpxPolicyLibrary
###########
#endregion
###########
