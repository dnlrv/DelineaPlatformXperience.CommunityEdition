# class for holding a Delinea Platform inventory Collection
[NoRunspaceAffinity()]
class DpxCollection
{
    # identity
    [System.String]$Id
    [System.String]$Drn

    # display
    [System.String]$Name
    [System.String]$Description

    # classification
    [System.String]$EntityType
    [System.String]$Type
    [System.String]$Status
    [System.String]$FromType
    [System.String]$ToType
    [System.String]$EffectiveAccessId

    # membership bookkeeping
    [System.Int32]$Results
    [System.Collections.Hashtable]$ResultsByType
    [System.Boolean]$IsFavorite
    [System.Boolean]$IsDeleted

    # query definition, normalized to hashtables (null becomes empty, never null)
    [System.Collections.Hashtable]$FilterQuery
    [System.Collections.Hashtable]$FromQuery
    [System.Collections.Hashtable]$ToQuery
    [System.Collections.Hashtable]$WithQuery

    # audit + lifecycle
    [System.DateTime]$CreatedAt
    [System.String]$CreatedBy
    [System.String]$CreatedByName
    [System.DateTime]$ModifiedAt
    [Nullable[System.DateTime]]$CalculatedAt

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxCollection() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxCollection($data)
    {
        $this.Init()
        if ($null -ne $data)
        {
            # whitelist-copy every declared, matching field from the API object
            Set-DpxEntityData $this $data
        }# if the source object exists (guards a null / error return)

        # keep the dynamic maps always-accessible
        if (-not $this.ResultsByType)
        {
            $this.ResultsByType = @{}
        }# if the results-by-type map is unset
        if (-not $this.FilterQuery)
        {
            $this.FilterQuery = @{}
        }# if the filter query map is unset
        if (-not $this.FromQuery)
        {
            $this.FromQuery = @{}
        }# if the from query map is unset
        if (-not $this.ToQuery)
        {
            $this.ToQuery = @{}
        }# if the to query map is unset
        if (-not $this.WithQuery)
        {
            $this.WithQuery = @{}
        }# if the with query map is unset
    }# DpxCollection($data)

    <#
        Init applies the custom type name that drives formatting and downstream helpers.
        [PSTypeName] is not resolvable as an attribute in PowerShell 7.6, so the type name
        is inserted into PSObject.TypeNames from every constructor instead. Verified to
        survive the pipeline.
    #>
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.Inventory.Collection')
    }# Init()
}# class DpxCollection
