# class for holding a Delinea Platform Policy Services Policy
[NoRunspaceAffinity()]
class DpxPolicy
{
    # identity
    [System.String]$Id
    [System.String]$LibraryId
    [System.String]$LibraryName
    [System.String]$Name
    [System.String]$Description

    # state (string values; the API enum is PolicyStatus / Owner / PolicyDeploymentState)
    [System.String]$Status            # PolicyStatus: Active, Disabled
    [System.String]$Level             # Owner: User, Platform
    [System.String]$DeploymentState   # PolicyDeploymentState: Active, Inactive, Activating, Deactivating, ActivationFailed, DeactivationFailed
    [System.String]$EnforcementPoint  # e.g. PrivilegeControlAgent; null when none

    # subjects / targets referenced by Delinea Resource Name (DRN)
    [System.String[]]$Subjects
    [System.String[]]$Targets

    # section data, normalized to hashtables by Set-DpxEntityData (null becomes empty, never null)
    [System.Collections.Hashtable]$Subject
    [System.Collections.Hashtable]$Target
    [System.Collections.Hashtable]$Rego
    [System.Collections.Hashtable]$Meta
    [System.Collections.Hashtable]$Audit

    # deployment failure detail, if any
    [System.Object[]]$DeploymentErrors

    # timestamps (nullable: a policy may not be deleted)
    [Nullable[System.DateTime]]$Updated
    [Nullable[System.DateTime]]$Deleted

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxPolicy() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxPolicy($data)
    {
        $this.Init()
        if ($null -ne $data)
        {
            # whitelist-copy every declared, matching field from the API object
            Set-DpxEntityData $this $data
        }# if the source object exists (guards a null / error return)

        # keep the section maps always-accessible (never null)
        if (-not $this.Subject)
        {
            $this.Subject = @{}
        }
        if (-not $this.Target)
        {
            $this.Target = @{}
        }
        if (-not $this.Rego)
        {
            $this.Rego = @{}
        }
        if (-not $this.Meta)
        {
            $this.Meta = @{}
        }
        if (-not $this.Audit)
        {
            $this.Audit = @{}
        }
    }# DpxPolicy($data)

    <#
        Init applies the custom type name that drives formatting (format.ps1xml) and the
        Restore helper. [PSTypeName] is not resolvable as an attribute in PowerShell 7.6,
        so the type name is inserted into PSObject.TypeNames from every constructor instead.
        Verified to survive the pipeline.
    #>
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.PolicyServices.Policy')
    }# Init()
}# class DpxPolicy
