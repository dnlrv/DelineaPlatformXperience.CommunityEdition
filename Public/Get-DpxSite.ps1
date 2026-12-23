###########
#region ### Get-DpxSite # CMDLETDESCRIPTION : Gets Sites from the Platform Engine Management surface :
###########
function Get-DpxSite
{
    <#
    .SYNOPSIS
    Get Delinea Platform Engine Management Sites.

    .DESCRIPTION
    This cmdlet provides an easy way to get the Sites on a connected Delinea Platform instance - the Engine Management Sites that group the workloads and engines of a deployment. It requires an existing, valid $DPXCEConnection to exist.

    With no parameters this cmdlet walks the documented search endpoint (POST engine-pool/api/Sites/search) page by page and returns every Site on the tenant. Pass -Id to use the documented by-id endpoint (GET engine-pool/api/Sites/{id}) for a single Site.

    The -Name, -SearchText, -WorkloadName, and -SortBy parameters map to the documented server-side search model and are applied by the API, not client-side.

    Each result is a DpxSite object (PSTypeName 'Delinea.Platform.EngineManagement.Site') carrying the Site's id, DRN, name, description, default and support-view flags, and its configured settings and secrets maps.

    .INPUTS
    None
    You can't pipe objects into this cmdlet.

    .OUTPUTS
    `DpxSite`
    This cmdlet outputs one DpxSite object per Site the endpoint returns, filtered by the supplied parameters.

    .EXAMPLE
    ```powershell
    Get-DpxSite
    ```
    This will get every Site in the connected Platform instance, walking the search endpoint page by page.

    .EXAMPLE
    ```powershell
    Get-DpxSite -Id 12345678-1234-1234-1234-1234567890ab
    ```
    This will get the single Site with that Id using the documented by-id endpoint.

    .EXAMPLE
    ```powershell
    Get-DpxSite -SearchText finance
    ```
    This will search Sites whose data matches "finance", applying the filter server-side.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-10
    - Version: 1.3.0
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
        # Get a single Site by its Id, via the documented by-id endpoint.
        [Parameter(Mandatory = $true, ParameterSetName = 'ById', Position = 0)]
        [System.String]$Id,

        # Search Sites by the documented API 'name' filter.
        [Parameter(ParameterSetName = 'Search')]
        [System.String]$Name,

        # Search Sites by the documented API 'searchText' free-text filter.
        [Parameter(ParameterSetName = 'Search')]
        [System.String]$SearchText,

        # Filter to Sites hosting the given workload name(s).
        [Parameter(ParameterSetName = 'Search')]
        [System.String[]]$WorkloadName,

        # Sort the search results by these Site field names (ascending, in supplied order).
        [Parameter(ParameterSetName = 'Search')]
        [System.String[]]$SortBy,

        # Page size for the search walk; also the per-request cap while auto-paging. Default 100.
        [Parameter(ParameterSetName = 'Search')]
        [System.Int32]$Take = 100,

        # Records to skip before returning. For manual paging; the auto-page walk advances this.
        [Parameter(ParameterSetName = 'Search')]
        [System.Int32]$Skip = 0
    )

    process
    {
        Write-Verbose ("Get-DpxSite invoked. Parameter set [{0}]. Id=[{1}]." -f $PSCmdlet.ParameterSetName, $Id)

        # ById: GET the single Site, unwrap SiteView.site, wrap in DpxSite
        if ($PSCmdlet.ParameterSetName -eq 'ById')
        {
            $result = Invoke-DpxAPI -APICall "engine-pool/api/Sites/$Id" -Method GET

            # surface an API error object instead of silently building an empty Site
            if ($result -is [DPXCEException])
            {
                return $result
            }# if the call returned an error envelope

            # a null result means the tenant returned nothing; guard before dereferencing .site
            if ($null -eq $result)
            {
                return
            }# if the endpoint returned nothing

            Write-Verbose ("Returning Site [{0}]." -f $Id)
            return ([DpxSite]::new($result.site))
        }# ById

        # Search: POST the search endpoint and auto-page through the results
        $skip = [System.Int64]$Skip
        $total = $null
        do
        {
            $body = @{
                name          = $Name
                searchText    = $SearchText
                workloadNames = $WorkloadName
                page          = @{ skip = $skip; take = $Take; getTotalCount = $true }
            }

            # build the sort model from the field names (ascending, in supplied order)
            if ($SortBy)
            {
                $body['sortBy'] = $SortBy | ForEach-Object { @{ name = $_; direction = 0; priority = 0 } }
            }# if sorting

            $page = Invoke-DpxAPI -APICall 'engine-pool/api/Sites/search' -Method POST -Body ($body | ConvertTo-Json -Depth 6)

            # surface an API error object instead of looping on it
            if ($page -is [DPXCEException])
            {
                return $page
            }# if the call returned an error envelope

            # a null result means the tenant returned nothing; guard before enumerating a fake row
            if ($null -eq $page)
            {
                return
            }# if the endpoint returned nothing

            # engine-pool wraps the collection as { sites: [...], totalRecords: N }, not a bare array
            if ($page -is [array])
            {
                $rows = @($page)
            }# the API returned a bare array
            elseif ($null -ne $page.sites)
            {
                $rows = @($page.sites)
            }# the engine-pool SitesResult envelope
            else
            {
                $rows = @($page)
            }# fallback: treat the object as a single record

            # capture the reported total for a clean stop condition
            if (($page -isnot [array]) -and ($null -ne $page.totalRecords))
            {
                $total = [System.Int64]$page.totalRecords
            }

            foreach ($row in $rows)
            {
                [DpxSite]::new($row)
            }# foreach returned site

            Write-Verbose ("Search page returned [{0}] row(s); totalRecords [{1}]." -f $rows.Count, $total)

            # stop on a short page (no more data) or once we've walked past what totalRecords reports
            if ($rows.Count -lt $Take)
            {
                break
            }# if this page was short
            if (($null -ne $total) -and (($skip + $rows.Count) -ge $total))
            {
                break
            }# if the walk has covered the reported total
            $skip += $rows.Count
        } while ($true)
    }# process
}# function Get-DpxSite
###########
#endregion
###########
