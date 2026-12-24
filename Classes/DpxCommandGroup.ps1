# class for holding a Delinea Platform Policy Services Command Group
[NoRunspaceAffinity()]
class DpxCommandGroup
{
    # identity
    [System.String]$Id
    [System.String]$Name
    [System.String]$Description

    # audit fields
    [System.String]$CreatedByIdentityName
    [Nullable[System.DateTime]]$Created
    [System.String]$UpdatedByIdentityName
    [Nullable[System.DateTime]]$Updated

    # membership counts (search/list rows carry these; the by-id result does not)
    [System.Int32]$CommandsCount
    [System.Int32]$PoliciesCount

    # membership detail, surfaced only by the by-id endpoint
    [System.String[]]$CommandIds
    [System.String[]]$PolicyIds

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxCommandGroup() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxCommandGroup($data)
    {
        $this.Init()
        if ($null -eq $data)
        {
            return
        }# if the source object exists (guards a null / error return)

        # the by-id GET wraps the entity as { commandGroup, policyIds, commandIds }; a search row is the bare DTO
        if ($null -ne $data.PSObject.Properties['commandGroup'])
        {
            # guard the wrapped entity: Set-DpxEntityData rejects a null Source
            if ($null -ne $data.commandGroup)
            {
                Set-DpxEntityData $this $data.commandGroup
            }# if the by-id payload carries the group

            # the membership arrays may be absent when the payload carries no group; keep them non-null
            if ($null -eq $data.commandIds)
            {
                $this.CommandIds = @()
            }
            else
            {
                $this.CommandIds = @($data.commandIds)
            }
            if ($null -eq $data.policyIds)
            {
                $this.PolicyIds = @()
            }
            else
            {
                $this.PolicyIds = @($data.policyIds)
            }
        }# if the by-id wrapper shape
        else
        {
            Set-DpxEntityData $this $data
        }# if a bare search row
    }# DpxCommandGroup($data)

    <#
        Init applies the custom type name that drives formatting (format.ps1xml) and the
        Restore helper. [PSTypeName] is not resolvable as an attribute in PowerShell 7.6,
        so the type name is inserted into PSObject.TypeNames from every constructor instead.
        Verified to survive the pipeline.
    #>
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.PolicyServices.CommandGroup')

        # counts only ship on list rows; a by-id result leaves them at 0
        $this.CommandsCount = 0
        $this.PoliciesCount = 0
    }# Init()
}# class DpxCommandGroup
