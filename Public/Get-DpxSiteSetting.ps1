###########
#region ### Get-DpxSiteSetting # CMDLETDESCRIPTION : Reconciles a Site's configured settings with its setting templates :
###########
function Get-DpxSiteSetting
{
    <#
    .SYNOPSIS
    Get the configured settings of a Delinea Platform Engine Management Site, reconciled with their templates.

    .DESCRIPTION
    This cmdlet provides an easy way to see the settings actually configured on a Delinea Platform Engine Management Site, reconciled against the setting-template catalog. It requires an existing, valid $DPXCEConnection to exist.

    The cmdlet combines the settings configured on the Site (DpxSite.Settings) with the setting-template catalog (see Get-DpxSiteSettingTemplate) to produce one row per configured setting. Each row carries the workload it belongs to, the setting key, the human-readable name, value type, and default taken from the template, and the configured value.

    Settings whose workload or key has no template entry (for example platform-level buckets that are not exposed as templates) are still returned, flagged with Source = 'raw' and blank template fields, so nothing is silently dropped. Secret material is never surfaced: a setting whose template marks it as a 'secretpicker' has its configured value masked ('***') in the output.

    .INPUTS
    DpxSite
    You can pipe a DpxSite object to this cmdlet; the value binds to the -Site parameter.

    .OUTPUTS
    `PSCustomObject`
    This cmdlet outputs one row per configured setting on the Site.

    .EXAMPLE
    ```powershell
    Get-DpxSite -Name Default | Get-DpxSiteSetting
    ```
    This will list every configured setting on the Default Site, with resolved names and values.

    .EXAMPLE
    ```powershell
    Get-DpxSiteSetting -SiteId 12345678-1234-1234-1234-1234567890ab
    ```
    This will list every configured setting on the Site with that Id.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-12
    - Version: 1.3.0
    - Prerequisites: An active $DPXCEConnection
    - Permissions: Depends on the target endpoint.

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding(DefaultParameterSetName = 'ById')]
    param
    (
        # Reconcile the settings of the Site with this Id.
        [Parameter(Mandatory = $true, ParameterSetName = 'ById', Position = 0)]
        [System.String]$SiteId,

        # Reconcile the settings of the given DpxSite (usually piped from Get-DpxSite); accepts pipeline input.
        [Parameter(Mandatory = $true, ParameterSetName = 'ByObject', ValueFromPipeline = $true)]
        [DpxSite]$Site
    )

    process
    {
        Write-Verbose ("Get-DpxSiteSetting invoked. Parameter set [{0}]." -f $PSCmdlet.ParameterSetName)

        # resolve the target Site. A supplied Site object already carries its Settings, so it is used
        # directly; an Id is looked up (SiteView { site: SiteDto }) and unwrapped.
        # NOTE: the local is named $resolvedSite on purpose. PowerShell variable names are case-insensitive,
        # so a local called $site would be the same variable as the -Site parameter and would clobber it.
        $resolvedSite = $null
        if ($PSCmdlet.ParameterSetName -eq 'ByObject')
        {
            $resolvedSite = $Site
            $SiteId = $Site.Id
        }# if a Site object was supplied
        else
        {
            $siteView = Invoke-DpxAPI -APICall "engine-pool/api/Sites/$SiteId" -Method GET
            if ($siteView -is [DPXCEException])
            {
                return $siteView
            }# if the site lookup returned an error envelope

            # a null result means the tenant returned nothing; guard before dereferencing .site
            if ($null -eq $siteView)
            {
                return
            }# if the endpoint returned nothing

            $resolvedSite = [DpxSite]::new($siteView.site)
        }# if a Site Id was supplied

        # an unset OR empty Settings map means there is nothing configured to reconcile (an empty
        # hashtable is truthy in PowerShell, so count, do not rely on -not alone)
        if (($null -eq $resolvedSite.Settings) -or ($resolvedSite.Settings.Count -eq 0))
        {
            Write-Verbose "Site has no configured settings."
            return
        }# if there is nothing configured to reconcile

        # pull the catalog so we can resolve configured keys to names / value types
        $templates = Get-DpxSiteSettingTemplate -SiteId $SiteId
        if ($templates -is [DPXCEException])
        {
            return $templates
        }# if the template lookup returned an error envelope

        # a null catalog means nothing to reconcile against; guard before indexing a fake entry
        if ($null -eq $templates)
        {
            return
        }# if the template lookup returned nothing

        # index the catalog: workloadId -> display name, and "workloadId::key" -> template entry
        $workloadName = @{}
        $templateByKey = @{}
        foreach ($wt in @($templates))
        {
            $workloadName[$wt.WorkloadId] = $wt.WorkloadDisplayName
            foreach ($st in @($wt.SettingTemplates))
            {
                $templateByKey["$($wt.WorkloadId)::$($st.Key)"] = $st
            }# if the workload carries setting templates
        }# foreach workload template view

        # walk the configured settings (instance), resolving each against the catalog
        foreach ($bucket in @($resolvedSite.Settings.GetEnumerator()))
        {
            $wlId = $bucket.Key
            $inner = $bucket.Value

            if ($inner -isnot [System.Collections.IDictionary])
            {
                continue
            }# if the bucket is not a key/value map

            foreach ($entry in @($inner.GetEnumerator()))
            {
                $key = $entry.Key
                $value = $entry.Value

                # look up the matching template (null when the key/workload has no catalog entry)
                $tmpl = $templateByKey["$wlId::$key"]

                # secret material is never surfaced: a secretpicker carries a secret reference, not a value
                if ($null -ne $tmpl -and $tmpl.ValueType -eq 'secretpicker')
                {
                    $displayValue = '***'
                }# if this setting is a secret picker
                else
                {
                    $displayValue = $value
                }# else a normal configured value

                # mark whether this setting came from the catalog or is an untemplated raw entry
                if ($null -ne $tmpl)
                {
                    $source = 'template'
                }# if the setting has a catalog entry
                else
                {
                    $source = 'raw'
                }# if the setting has no catalog entry

                [pscustomobject]@{
                    WorkloadId        = $wlId
                    WorkloadName      = $workloadName[$wlId]
                    Key               = $key
                    Name              = $tmpl.Name
                    ValueType         = $tmpl.ValueType
                    Optional          = $tmpl.Optional
                    Default           = $tmpl.DefaultValue
                    Value             = $displayValue
                    Source            = $source
                }
            }# foreach configured setting in the bucket
        }# foreach settings bucket on the site
    }# process one Site
}# function Get-DpxSiteSetting
###########
#endregion
###########
