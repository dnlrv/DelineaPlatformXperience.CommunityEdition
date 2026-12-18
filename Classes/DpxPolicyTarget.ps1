# class for holding a Delinea Platform Policy Services policy target (instance or collection)
[NoRunspaceAffinity()]
class DpxPolicyTarget
{
    # identity
    [System.String]$Id
    [System.String]$Name
    [System.String]$Type                  # e.g. Server, Collection
    [System.String]$Domain
    [System.String]$DelineaResourceName   # DRN of the target on its original source

    # operating-system detail (server instances)
    [System.String]$OperatingSystemType
    [System.String]$OperatingSystemName

    # status / enforcement detail
    [System.String]$Status
    [System.String]$NotEnforcedReason     # why this target is not enforced
    [System.String]$ExternalId
    [System.String]$InventoryId           # id inside the inventory DB

    # collections this instance belongs to (each { id, name, type, ... }), populated with -IncludeCollections
    [System.Object[]]$TargetSource

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxPolicyTarget() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxPolicyTarget($data)
    {
        $this.Init()
        if ($null -ne $data)
        {
            # whitelist-copy every declared, matching field from the API object
            Set-DpxEntityData $this $data
        }# if the source object exists (guards a null / error return)
    }# DpxPolicyTarget($data)

    <#
        Init applies the custom type name that drives formatting and the Restore helper.
        [PSTypeName] is not resolvable as an attribute in PowerShell 7.6, so the type name is
        inserted into PSObject.TypeNames from every constructor instead. Verified to survive the pipeline.
    #>
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.PolicyServices.Instance')
    }# Init()
}# class DpxPolicyTarget
