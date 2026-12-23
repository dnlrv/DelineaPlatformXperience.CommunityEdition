###########
#region ### Get-DpxSiteSettingTemplate # CMDLETDESCRIPTION : Gets the configurable setting templates for a Platform Engine Management Site :
###########
function Get-DpxSiteSettingTemplate
{
    <#
    .SYNOPSIS
    Get the configurable setting templates for a Delinea Platform Engine Management Site.

    .DESCRIPTION
    This cmdlet provides an easy way to get the setting-template catalog for a Site on a connected Delinea Platform instance - the set of settings each workload on the Site CAN be configured with. It requires an existing, valid $DPXCEConnection to exist.

    Each result is a DpxWorkloadSettingTemplate - one entry per workload configured on the Site - and each carries its own SettingTemplate[] listing the individual settings that workload exposes (key, display name, value type, default, and the validation rules).

    This is the catalog (what CAN be configured). The values actually set on a Site ride on the Site object itself (DpxSite.Settings); use Get-DpxSiteSetting to see the two reconciled together.

    .INPUTS
    DpxSite
    You can pipe a DpxSite object to this cmdlet; the value binds to the -Site parameter.

    .OUTPUTS
    `DpxWorkloadSettingTemplate`
    This cmdlet outputs one object per workload on the Site, each with its SettingTemplate[] collection.

    .EXAMPLE
    ```powershell
    Get-DpxSiteSettingTemplate -SiteId 12345678-1234-1234-1234-1234567890ab
    ```
    This will get the setting-template catalog for the Site with that Id.

    .EXAMPLE
    ```powershell
    Get-DpxSite | Get-DpxSiteSettingTemplate
    ```
    This will get the setting-template catalog for every Site in the connected instance.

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
        # Get the setting templates for the Site with this Id.
        [Parameter(Mandatory = $true, ParameterSetName = 'ById', Position = 0)]
        [System.String]$SiteId,

        # Get the setting templates for the given DpxSite (usually piped from Get-DpxSite); accepts pipeline input.
        [Parameter(Mandatory = $true, ParameterSetName = 'ByObject', ValueFromPipeline = $true)]
        [DpxSite]$Site
    )

    process
    {
        Write-Verbose ("Get-DpxSiteSettingTemplate invoked. Parameter set [{0}]." -f $PSCmdlet.ParameterSetName)

        # resolve the target Site Id from either parameter set
        if ($PSCmdlet.ParameterSetName -eq 'ByObject')
        {
            $SiteId = $Site.Id
        }# if a Site object was supplied
        else
        {
            Write-Verbose ("Target Site Id [{0}]." -f $SiteId)
        }# if a Site Id was supplied

        # GET the setting templates; engine-pool returns a bare array of WorkloadSettingTemplateView
        $result = Invoke-DpxAPI -APICall "engine-pool/api/Sites/$SiteId/settingtemplates" -Method GET

        # surface an API error object instead of silently building nothing
        if ($result -is [DPXCEException])
        {
            return $result
        }# if the call returned an error envelope

        # a null result means the tenant returned nothing; guard before enumerating a fake row
        if ($null -eq $result)
        {
            return
        }# if the endpoint returned nothing

        # engine-pool has wrapped its collections before; unwrap .templates if present, else use the array
        if ($result -is [array])
        {
            $rows = @($result)
        }# the API returned a bare array
        elseif ($null -ne $result.templates)
        {
            $rows = @($result.templates)
        }# a wrapped envelope, just in case
        else
        {
            $rows = @($result)
        }# fallback: treat the object as a single record

        foreach ($row in $rows)
        {
            [DpxWorkloadSettingTemplate]::new($row)
        }# foreach returned workload template view
    }# process one Site
}# function Get-DpxSiteSettingTemplate
###########
#endregion
###########
