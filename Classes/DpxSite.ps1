# class for holding a Delinea Platform Engine Management Site
[NoRunspaceAffinity()]
class DpxSite
{
    # identity
    [System.String]$Id
    [System.String]$Drn

    # display / flags
    [System.String]$Name
    [System.String]$Description
    [Nullable[System.Boolean]]$IsDefault
    [Nullable[System.Boolean]]$AllowSupportToViewData

    # dynamic config, normalized to hashtables (null becomes empty, never null)
    [System.Collections.Hashtable]$Settings
    [System.Collections.Hashtable]$Secrets

    # audit + concurrency tail (shared by every engine-management entity)
    [System.DateTime]$CreatedOn
    [System.String]$CreatedBy
    [System.DateTime]$ModifiedOn
    [System.String]$ModifiedBy
    [System.String]$Stamp         # optimistic-concurrency token, not a key

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxSite() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxSite($data)
    {
        $this.Init()
        if ($null -ne $data)
        {
            # whitelist-copy every declared, matching field from the API object
            Set-DpxEntityData $this $data
        }# if the source object exists (guards a null / error return)

        # keep the dynamic maps always-accessible
        if (-not $this.Settings)
        {
            $this.Settings = @{}
        }# if the settings map is unset
        if (-not $this.Secrets)
        {
            $this.Secrets = @{}
        }# if the secrets map is unset
    }# DpxSite($data)

    <#
        Actor methods slot in here later, all calling the same Invoke-DpxAPI seam.
        Example shape (not building yet):

            [DpxSite] Refresh()
            {
                $data = Invoke-DpxAPI -APICall "engine-pool/api/Sites/$($this.Id)"
                Set-DpxEntityData $this $data   # re-hydrate in place, methods preserved
                return $this
            }
    #>

    <#
        Init applies the custom type name that drives formatting (format.ps1xml) and the
        Restore helper. [PSTypeName] is not resolvable as an attribute in PowerShell 7.6,
        so the type name is inserted into PSObject.TypeNames from every constructor instead.
        Verified to survive the pipeline.
    #>
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.EngineManagement.Site')
    }# Init()
}# class DpxSite
