###########
#region ### Get-DpxCollection # CMDLETDESCRIPTION : Gets collections from the Delinea Platform inventory API :
###########
function Get-DpxCollection
{
    <#
    .SYNOPSIS
    Get Delinea Platform account inventory collections.

    .DESCRIPTION
    This cmdlet provides an easy way to get the account inventory collections on a connected Delinea Platform instance - the named sets of accounts, assets, groups, computers, and other entities that drive policy, access, and reporting. It requires an existing, valid $DPXCEConnection to exist.

    With no parameters this cmdlet walks the documented inventory collection search endpoint (POST inventory/api/collection/search) page by page and returns every collection on the tenant. Pass -CollectionId to use the documented by-id endpoint (GET inventory/api/collection/{id}) for a single collection.

    The remaining parameters map to the documented server-side search filter (CollectionFilterModel) and are applied by the API, not client-side. All filters are optional and combine when more than one is supplied.

    Each result is a DpxCollection object (PSTypeName 'Delinea.Platform.Inventory.Collection') carrying the collection's id, DRN, name, description, entity type, status, source and target access types, favorite and deleted flags, result counts, and the saved query definition.

    .INPUTS
    System.String
    You can pipe an object with an Id property to this cmdlet; the value binds to -CollectionId by property name.

    .OUTPUTS
    `DpxCollection`
    This cmdlet outputs one DpxCollection object per collection the endpoint returns, filtered by the supplied parameters. With -IdOnly, one System.String per collection carrying just the id.

    .EXAMPLE
    ```powershell
    Get-DpxCollection
    ```
    This will get every collection in the connected Platform instance, walking the search endpoint page by page.

    .EXAMPLE
    ```powershell
    Get-DpxCollection -CollectionId 8f2c1a33-6b9e-4d3f-9c21-7a4e5b6c8d10
    ```
    This will get the single collection with that id using the documented by-id endpoint.

    .EXAMPLE
    ```powershell
    Get-DpxCollection -EntityType Account -IdOnly
    ```
    This will get the ids of every Account-type collection, applying the filter server-side.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-15
    - Version: 1.4.0
    - Prerequisites: An active $DPXCEConnection
    - Permissions: The permission required by the target endpoint.

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding(DefaultParameterSetName = 'Search')]
    param
    (
        # Return only the collection with this id, via the documented by-id endpoint (or piped in by property name).
        [Parameter(Mandatory = $true, ParameterSetName = 'ById', ValueFromPipelineByPropertyName = $true)]
        [Alias('Id')]
        [System.String]$CollectionId,

        # Return only collections whose name matches the API name filter.
        [Parameter(Mandatory = $false, ParameterSetName = 'Search')]
        [System.String]$Name,

        # Return only collections of these entity types (for example Account, Asset, Group).
        [Parameter(Mandatory = $false, ParameterSetName = 'Search')]
        [ValidateSet('Asset', 'Group', 'Account', 'Computer', 'Activity', 'Membership', 'AccessPolicy', 'WebApplication', 'RemoteApplication', 'SessionRecording', 'Movie', 'Llm', 'Database', 'K8', 'Mixed')]
        [System.String[]]$EntityType,

        # Return only collections in these statuses (for example Ready, Empty, Error).
        [Parameter(Mandatory = $false, ParameterSetName = 'Search')]
        [ValidateSet('Init', 'Ready', 'Empty', 'Error', 'Static', 'InProgress', 'ExceedResults', 'PendingDeletion', 'CircularReferenceError')]
        [System.String[]]$Status,

        # Also return deleted collections - the search filter defaults to excluding them.
        [Parameter(Mandatory = $false, ParameterSetName = 'Search')]
        [Switch]$IsDeleted,

        # Return only the collection id instead of the DpxCollection object.
        [Parameter(Mandatory = $false, HelpMessage = "Emit only the collection id.")]
        [Switch]$IdOnly,

        # Page size for the search walk. Default 100.
        [Parameter(Mandatory = $false, ParameterSetName = 'Search')]
        [System.Int32]$RecordsPerPage = 100
    )

    process
    {
        Write-Verbose ("Get-DpxCollection invoked. Parameter set [{0}]. CollectionId=[{1}]." -f $PSCmdlet.ParameterSetName, $CollectionId)

        # ById: GET the single collection. The documented response is a bare CollectionView (no envelope wrapper).
        if ($PSCmdlet.ParameterSetName -eq 'ById')
        {
            $result = Invoke-DpxAPI -APICall ("inventory/api/collection/{0}" -f $CollectionId) -Method GET

            # surface an API error object instead of silently building an empty collection
            if ($result -is [DPXCEException])
            {
                return $result
            }# if the call returned an error envelope

            # a null result means the tenant returned nothing; guard before wrapping an empty object
            if ($null -eq $result)
            {
                return
            }# if the endpoint returned nothing

            Write-Verbose ("Returning collection [{0}]." -f $CollectionId)
            $collection = [DpxCollection]::new($result)
            if ($IdOnly)
            {
                return $collection.Id
            }# if only the collection id is requested
            return $collection
        }# ById

        # Search: POST the search endpoint and auto-page through every page. The response is the
        # CollectionsView envelope ({ collections[], skip, limit, total }), unwrapped below.
        $pageNumber = 0
        $total = $null

        # map the bound parameters onto the documented CollectionFilterModel
        $filter = @{}
        if ($PSBoundParameters.ContainsKey('Name'))
        {
            $filter['name'] = $Name
        }# if -Name is bound
        if ($PSBoundParameters.ContainsKey('EntityType'))
        {
            $filter['entityType'] = @($EntityType)
        }# if -EntityType is bound
        if ($PSBoundParameters.ContainsKey('Status'))
        {
            $filter['status'] = @($Status)
        }# if -Status is bound
        if ($PSBoundParameters.ContainsKey('IsDeleted'))
        {
            $filter['isDeleted'] = $true
        }# if -IsDeleted is bound

        do
        {
            $body = @{
                filter     = $filter
                pagination = @{ recordsPerPage = $RecordsPerPage; pageNumber = $pageNumber }
            }

            $page = Invoke-DpxAPI -APICall 'inventory/api/collection/search' -Method POST -Body ($body | ConvertTo-Json -Depth 6)

            # surface an API error object instead of looping on it
            if ($page -is [DPXCEException])
            {
                return $page
            }# if the call returned an error envelope

            if ($null -eq $page)
            {
                return
            }# if the endpoint returned nothing

            # Normalize the response to a flat list of collection objects. The documented shape is the
            # CollectionsView envelope ({ collections: [...] }); test for the array shape FIRST, because
            # member enumeration (.collections) on a plain array returns a non-null empty collection.
            $rows = New-Object System.Collections.Generic.List[object]
            if ($page -is [array])
            {
                foreach ($row in $page)
                {
                    $rows.Add($row)
                }# foreach row
            }# bare array shape
            elseif ($null -ne $page.collections)
            {
                foreach ($row in $page.collections)
                {
                    $rows.Add($row)
                }# foreach row
            }# CollectionsView envelope shape
            else
            {
                $rows.Add($page)
            }# single object shape

            # capture the reported total for a clean stop condition
            if (($page -isnot [array]) -and ($null -ne $page.total))
            {
                $total = [System.Int64]$page.total
            }# if the envelope reports a total

            foreach ($row in $rows)
            {
                $collection = [DpxCollection]::new($row)
                if ($IdOnly)
                {
                    $collection.Id
                }# if only the collection id is requested
                else
                {
                    $collection
                }# if the full collection is requested
            }# foreach returned collection

            Write-Verbose ("Search page [{0}] returned [{1}] row(s); total [{2}]." -f $pageNumber, $rows.Count, $total)

            # stop on a short page (no more data) or once the walk has covered the reported total
            if ($rows.Count -lt $RecordsPerPage)
            {
                break
            }# if this page was short
            if (($null -ne $total) -and ((($pageNumber + 1) * $RecordsPerPage) -ge $total))
            {
                break
            }# if the walk has covered the reported total
            $pageNumber++
        } while ($true)
    }# process
}# function Get-DpxCollection
###########
#endregion
###########
