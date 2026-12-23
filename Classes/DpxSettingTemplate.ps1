#region ### classes DpxSettingTemplate + DpxWorkloadSettingTemplate # Engine Management Site setting catalog :

# These two classes live in one file on purpose. The dot-source loaders (Cloud Grab / Local)
# dot-source every *.ps1 off $PSScriptRoot in an unsorted order, and DpxWorkloadSettingTemplate
# declares a [DpxSettingTemplate[]] property. Co-locating them (dependency first) guarantees the
# base type is defined before the one that references it, regardless of file load order.

# class for one configurable Site setting template (a single catalog entry)
[NoRunspaceAffinity()]
class DpxSettingTemplate
{
    [System.String]$Key
    [System.String]$Name
    [System.String]$ValueType
    [System.String]$DefaultValue
    [System.String]$Description
    [System.String]$ErrorMessage
    [System.String]$Regex
    [Nullable[System.Int32]]$MaxCharacters
    [Nullable[System.Boolean]]$Optional

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxSettingTemplate() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxSettingTemplate($data)
    {
        $this.Init()
        if ($null -ne $data)
        {
            # whitelist-copy every declared, matching field from the API object
            Set-DpxEntityData $this $data
        }# if the source object exists (guards a null / error return)
    }# DpxSettingTemplate($data)

    <#
        Init applies the custom type name that drives formatting (format.ps1xml) and the
        Restore helper. [PSTypeName] is not resolvable as an attribute in PowerShell 7.6,
        so the type name is inserted into PSObject.TypeNames from every constructor instead.
        Verified to survive the pipeline.
    #>
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.EngineManagement.SettingTemplate')
    }# Init()
}# class DpxSettingTemplate

# class for a workload's set of setting templates (one entry per workload on the Site)
[NoRunspaceAffinity()]
class DpxWorkloadSettingTemplate
{
    [System.String]$WorkloadId
    [System.String]$WorkloadName
    [System.String]$WorkloadDisplayName
    [System.String]$WorkloadKbLink

    # the workload's individual setting templates. The typed property coerces each raw
    # template PSCustomObject into a DpxSettingTemplate through its single-arg constructor,
    # so Set-DpxEntityData can copy the array straight onto it (verified on PS 7.6.11).
    [DpxSettingTemplate[]]$SettingTemplates

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxWorkloadSettingTemplate()
    {
        $this.Init()
        $this.SettingTemplates = @()
    }# DpxWorkloadSettingTemplate()

    # light constructor: map fields only, no API calls
    DpxWorkloadSettingTemplate($data)
    {
        $this.Init()
        $this.SettingTemplates = @()
        if ($null -ne $data)
        {
            # whitelist-copy the scalar fields; the typed SettingTemplates[] property coerces
            # the raw template objects into DpxSettingTemplate instances (see the property note)
            Set-DpxEntityData $this $data
        }# if the source object exists (guards a null / error return)
    }# DpxWorkloadSettingTemplate($data)

    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.EngineManagement.WorkloadSettingTemplate')
    }# Init()
}# class DpxWorkloadSettingTemplate

#endregion
