# class for holding a Delinea Platform Policy Services Command
[NoRunspaceAffinity()]
class DpxCommand
{
    # identity
    [System.String]$Id
    [System.String]$Name
    [System.String]$Description

    # match definition (string values; the API enums are OperatingSystem / ExpressionType / CommandMatchPath)
    [System.String]$OperatingSystem  # OperatingSystem: Linux, Windows
    [System.String]$ExpressionType   # ExpressionType: Glob, Regex
    [System.String]$MatchPathType    # CommandMatchPath: StandardSystem, SpecifyMatch, StandardUser, SystemSearch
    [System.String[]]$MatchPaths

    # ownership and origin
    [System.String]$Owner            # Owner: User, Platform
    [System.String]$FeatureFlag
    [System.String]$LibraryId
    [System.String]$LibraryName
    [System.String]$CommandText

    # run-as and application matching (string values; the API enum is CommandRunAs)
    [System.String]$RunAsType        # CommandRunAs: Root, SpecifyUser, SpecifyGroup, LocalUser, LocalGroup, ActiveDirectoryUser, ActiveDirectoryGroup
    [System.String]$RunAs
    [System.String]$Application
    [System.String]$Argument

    # audit fields
    [System.String]$CreatedByIdentityName
    [Nullable[System.DateTime]]$Created
    [System.String]$UpdatedByIdentityName
    [Nullable[System.DateTime]]$Updated

    # group membership, surfaced only by the by-id endpoint
    [System.String[]]$GroupIds

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxCommand() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxCommand($data)
    {
        $this.Init()
        if ($null -eq $data)
        {
            return
        }# if the source object exists (guards a null / error return)

        # the by-id GET wraps the entity as { command, groupIds }; a search row is the bare Command
        if ($null -ne $data.PSObject.Properties['command'])
        {
            # guard the wrapped entity: Set-DpxEntityData rejects a null Source
            if ($null -ne $data.command)
            {
                Set-DpxEntityData $this $data.command
            }# if the by-id payload carries the command

            # groupIds may be absent when the payload carries no command; keep the array non-null
            if ($null -eq $data.groupIds)
            {
                $this.GroupIds = @()
            }
            else
            {
                $this.GroupIds = @($data.groupIds)
            }
        }# if the by-id wrapper shape
        else
        {
            Set-DpxEntityData $this $data
        }# if a bare search row
    }# DpxCommand($data)

    <#
        Init applies the custom type name that drives formatting (format.ps1xml) and the
        Restore helper. [PSTypeName] is not resolvable as an attribute in PowerShell 7.6,
        so the type name is inserted into PSObject.TypeNames from every constructor instead.
        Verified to survive the pipeline.
    #>
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.PolicyServices.Command')
    }# Init()
}# class DpxCommand
