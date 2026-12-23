###########
#region ### Get-DpxEngine # CMDLETDESCRIPTION : Gets engines from the Delinea Platform engine-pool API :
###########
function Get-DpxEngine
{
    <#
    .SYNOPSIS
    Get Delinea Platform engine-pool engines.

    .DESCRIPTION
    This cmdlet provides an easy way to enumerate the engines on a connected Delinea Platform instance - the hosts that run the workload capabilities associated with one or more Sites. It requires an existing, valid $DPXCEConnection to exist.

    There is no bare "get all engines" endpoint, so enumeration always goes through the documented search endpoint (POST engine-pool/api/Engines/search) and is auto-paged off the returned totalRecords; -EngineId uses the documented by-id endpoint (GET engine-pool/api/Engines/{id}) for a single engine, and -SiteId / -Site scope the search to one Site. -Name restricts the search to an exact engine name and must be combined with a Site, because engine names are not unique across the tenant.

    Each result is a DpxEngine object (PSTypeName 'Delinea.Platform.EngineManagement.DpxEngine') carrying the engine's id, machine name, name, state, Site association, OS, primary function, group ids, collection DRNs, and update settings.

    .INPUTS
    DpxSite
    You can pipe a DpxSite object to this cmdlet; the value binds to -Site and restricts the search to that Site.

    .OUTPUTS
    `DpxEngine`
    This cmdlet outputs one DpxEngine object per engine the endpoint returns.

    .EXAMPLE
    ```powershell
    Get-DpxEngine
    ```
    This will get every engine in the connected Platform instance.

    .EXAMPLE
    ```powershell
    Get-DpxEngine -EngineId cbf4ccaf-a7b5-40a7-be81-56ad3c0610c2
    ```
    This will get the single engine with that UUID using the documented by-id endpoint.

    .EXAMPLE
    ```powershell
    Get-DpxSite -Name Default | Get-DpxEngine
    ```
    This will get every engine registered to the Default Site, scoped by the piped DpxSite object.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-10
    - Version: 1.3.0
    - Prerequisites: An active $DPXCEConnection
    - Permissions: Depends on the target endpoint.
    - EngineState filter values (Pending, Online, KeyRotationPending, Stopped, Offline = 0-4) are confirmed against the live tenant; the undocumented 5-8 slots are not named by the Engine Management docs.

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding(DefaultParameterSetName = 'GetAll')]
    param
    (
        # Return the engine with this UUID, via the documented by-id endpoint.
        [Parameter(Mandatory = $true, ParameterSetName = 'ById')]
        [System.String]$EngineId,

        # Restrict the search to the Site with this UUID.
        [Parameter(Mandatory = $true, ParameterSetName = 'BySiteId')]
        [Parameter(Mandatory = $true, ParameterSetName = 'BySiteIdName')]
        [System.String]$SiteId,

        # A DpxSite object to restrict the search to; accepts pipeline input.
        [Parameter(Mandatory = $true, ParameterSetName = 'BySiteObject', ValueFromPipeline = $true)]
        [Parameter(Mandatory = $true, ParameterSetName = 'ByName', ValueFromPipeline = $true)]
        [DpxSite]$Site,

        # Return only the engine whose name matches this value exactly. Requires a Site (-Site or -SiteId), because engine names are not unique across the tenant.
        [Parameter(Mandatory = $true, ParameterSetName = 'ByName')]
        [Parameter(Mandatory = $true, ParameterSetName = 'BySiteIdName')]
        [System.String]$Name,

        # Restrict the search to engines in these EngineState value(s). Combines with -SiteId or -Site.
        [Parameter(ParameterSetName = 'GetAll')]
        [Parameter(ParameterSetName = 'BySiteId')]
        [Parameter(ParameterSetName = 'BySiteObject')]
        [EngineState[]]$State,

        # Maximum number of engines to request per search page. Default 100.
        [Parameter(ParameterSetName = 'GetAll')]
        [Parameter(ParameterSetName = 'BySiteId')]
        [Parameter(ParameterSetName = 'BySiteObject')]
        [Parameter(ParameterSetName = 'BySiteIdName')]
        [Parameter(ParameterSetName = 'ByName')]
        [System.Int32]$Take = 100,

        # Number of engines to skip before returning results (for offset paging). Default 0.
        [Parameter(ParameterSetName = 'GetAll')]
        [Parameter(ParameterSetName = 'BySiteId')]
        [Parameter(ParameterSetName = 'BySiteObject')]
        [Parameter(ParameterSetName = 'BySiteIdName')]
        [Parameter(ParameterSetName = 'ByName')]
        [System.Int32]$Skip = 0
    )

    process
    {
        Write-Verbose ("Get-DpxEngine invoked. Parameter set [{0}]. EngineId=[{1}]." -f $PSCmdlet.ParameterSetName, $EngineId)

        # ById: direct GET of a single engine, no search and no paging.
        if ($PSCmdlet.ParameterSetName -eq 'ById')
        {
            $result = Invoke-DpxAPI -APICall ("engine-pool/api/Engines/{0}" -f $EngineId)

            # surface an API error object instead of silently building an empty engine
            if ($result -is [DPXCEException])
            {
                return $result
            }# if the call returned an error envelope

            # a null result means the tenant returned nothing; guard before wrapping an empty object
            if ($null -eq $result)
            {
                return
            }# if the endpoint returned nothing

            Write-Verbose ("Returning engine [{0}]." -f $EngineId)
            return ([DpxEngine]::new($result))
        }# ById

        # Resolve the Site scope: an explicit -SiteId, or the -Site object from the pipeline.
        $siteIds = $null
        if ($PSBoundParameters.ContainsKey('SiteId'))
        {
            $siteIds = @($SiteId)
        }
        elseif ($PSBoundParameters.ContainsKey('Site'))
        {
            $siteIds = @($Site.Id)
        }# resolve site scope

        # Build the search body once; only the page block changes per iteration.
        $body = @{ page = @{ skip = 0; take = $Take; getTotalCount = $true } }
        if ($null -ne $siteIds)
        {
            $body['siteIds'] = $siteIds
        }# scope to site(s)
        if ($Name)
        {
            $body['name'] = $Name
        }# exact name filter
        if ($State)
        {
            # EngineState serializes to its underlying integer for the API's states[] filter.
            $body['states'] = @($State)
        }# state filter

        $skipCursor = [System.Int64]$Skip
        $total = $null
        do
        {
            $body['page'] = @{ skip = $skipCursor; take = $Take; getTotalCount = $true }

            $page = Invoke-DpxAPI -APICall 'engine-pool/api/Engines/search' -Method POST -Body ($body | ConvertTo-Json -Depth 6)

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

            # engine-pool wraps the collection as { engines: [...], totalRecords: N }, not a bare array
            if ($page -is [array])
            {
                $rows = @($page)
            }# the API returned a bare array
            elseif ($null -ne $page.engines)
            {
                $rows = @($page.engines)
            }# the engine-pool EnginesResult envelope
            else
            {
                $rows = @($page)
            }# fallback: treat the object as a single record

            # capture the reported total for a clean stop condition
            if (($page -isnot [array]) -and ($null -ne $page.totalRecords))
            {
                $total = [System.Int64]$page.totalRecords
            }# totalRecords

            foreach ($row in $rows)
            {
                [DpxEngine]::new($row)
            }# foreach returned engine

            Write-Verbose ("Search page returned [{0}] engine(s); totalRecords [{1}]." -f $rows.Count, $total)

            # stop on a short page (no more data) or once we've walked past what totalRecords reports
            if ($rows.Count -lt $Take)
            {
                break
            }# if this page was short
            if (($null -ne $total) -and (($skipCursor + $rows.Count) -ge $total))
            {
                break
            }# if the walk has covered the reported total
            $skipCursor += $rows.Count
        } while ($true)
    }# process
}# function Get-DpxEngine
###########
#endregion
###########
