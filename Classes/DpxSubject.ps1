# class for holding a Delinea Platform Policy Services direct subject
[NoRunspaceAffinity()]
class DpxSubject
{
    # identity
    [System.String]$Id
    [System.String]$Name
    [System.String]$Domain
    [System.String]$Type             # subject kind: User or Group
    [System.String]$SubType          # finer-grained subtype (e.g. directory source)

    # the groups this subject belongs to (ids / DRNs)
    [System.String[]]$ContainingGroupIds

    # policies assigned to this subject: each is { id, libraryId, libraryName, name, actionId }
    [System.Object[]]$Policies

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxSubject() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxSubject($data)
    {
        $this.Init()
        if ($null -ne $data)
        {
            # whitelist-copy every declared, matching field from the API object
            Set-DpxEntityData $this $data
        }# if the source object exists (guards a null / error return)
    }# DpxSubject($data)

    <#
        Init applies the custom type name that drives formatting and the Restore helper.
        [PSTypeName] is not resolvable as an attribute in PowerShell 7.6, so the type name is
        inserted into PSObject.TypeNames from every constructor instead. Verified to survive the pipeline.
    #>
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.PolicyServices.Subject')
    }# Init()
}# class DpxSubject
