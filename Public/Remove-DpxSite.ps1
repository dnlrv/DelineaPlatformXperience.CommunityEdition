###########
#region ### Remove-DpxSite # CMDLETDESCRIPTION : Deletes an Engine Management Site :
###########
function Remove-DpxSite
{
    <#
    .SYNOPSIS
    Delete an existing Site from the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to delete a Site on a connected Delinea Platform instance - an Engine Management Site that groups the workloads and engines of a deployment. It requires an existing, valid $DPXCEConnection to exist.

    This cmdlet calls the documented engine-pool/api/Sites/{id} endpoint (DELETE). The endpoint reports success with a 204 No Content response, so on success the cmdlet returns without emitting an object, like the standard Remove-* verb family.

    Because deletion is destructive, this cmdlet carries ConfirmImpact = 'High', so the default $ConfirmPreference prompts before any delete actually runs - an accidental remove always stops at the confirmation. -WhatIf and -Confirm are available through the same mechanism (SupportsShouldProcess): -WhatIf shows what would be deleted without calling the API, and a user who wants no prompt must pass -Confirm:$false deliberately.

    There are two ways to target the Site to delete, matching Set-DpxSite:
    - Pipe a DpxSite object (from Get-DpxSite) - its Id identifies the Site to delete.
    - Pass -SiteId with the Site's id.

    -Name is deliberately NOT accepted to target a Site: names are not a reliable identity. Find by name with Get-DpxSite, then pipe the object or pass its id.

    .INPUTS
    DpxSite
    You can pipe a DpxSite object from Get-DpxSite to this cmdlet; its Id identifies the Site to delete and must be present.

    .OUTPUTS
    None
    This cmdlet returns no object on a successful delete, matching the Remove-* verb family. A failed delete (for example a 404 for an unknown id) surfaces as an error object.

    .EXAMPLE
    ```powershell
    Get-DpxSite -Name "Finance Production" | Remove-DpxSite
    ```
    This will confirm (unless -Confirm:$false is passed) and then delete the Site named "Finance Production".

    .EXAMPLE
    ```powershell
    Remove-DpxSite -SiteId 12345678-1234-1234-1234-1234567890ab -Confirm:$false
    ```
    This will delete the Site with that Id without prompting - only use this when you are sure.

    .EXAMPLE
    ```powershell
    Get-DpxSite -Name "Finance Production" | Remove-DpxSite -WhatIf
    ```
    This will show what would be deleted without calling the API, since the cmdlet supports ShouldProcess.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-24
    - Version: 1.3.5
    - Prerequisites: An active $DPXCEConnection
    - Permissions: Depends on the target endpoint.

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param
    (
        # The Site to delete, usually piped from Get-DpxSite; its Id identifies the Site (ByObject set).
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, Position = 0, ParameterSetName = 'ByObject')]
        [DpxSite]$Site,

        # The id of the Site to delete (ById set).
        [Parameter(Mandatory = $true, Position = 0, ParameterSetName = 'ById')]
        [Alias('Id')]
        [System.String]$SiteId
    )

    process
    {
        Write-Verbose ("Remove-DpxSite invoked. Parameter set [{0}]. SiteId=[{1}]." -f $PSCmdlet.ParameterSetName, $SiteId)

        # ByObject: the piped DpxSite must carry an Id - a Site without one has no identity to
        # delete and means something went upstream (a fresh object, or an error).
        if ($PSCmdlet.ParameterSetName -eq 'ByObject')
        {
            if ([System.String]::IsNullOrEmpty($Site.Id))
            {
                throw "Remove-DpxSite requires a Site with an Id to delete. The piped Site has none - get it with Get-DpxSite first."
            }# if the piped Site is not tied to an existing entity

            $targetId = $Site.Id
            $targetName = $Site.Name
        }# ByObject
        else
        {
            $targetId = $SiteId
            $targetName = $SiteId
        }# ById

        # confirm before calling the delete endpoint. ConfirmImpact = 'High' makes this prompt
        # by default; under -WhatIf ShouldProcess returns false, so no API call is ever made.
        if (-not $PSCmdlet.ShouldProcess($targetName, ("Delete Site {0}" -f $targetId)))
        {
            return
        }# if the user declined the ShouldProcess prompt / running under -WhatIf

        # DELETE /api/Sites/{id} is a documented synchronous delete; it goes straight through
        # Invoke-DpxAPI (notable: without the DELETE addition to Invoke-DpxAPI's Method set,
        # the DELETE verb could not be issued by the module at all).
        $data = Invoke-DpxAPI -APICall ("engine-pool/api/Sites/{0}" -f $targetId) -Method DELETE

        # surface an API error object instead of treating it as a delete result (a 404 for an
        # unknown id, for example, arrives here as a DPXCEException from the non-2xx status)
        if ($data -is [DPXCEException])
        {
            return $data
        }# if the call returned an error envelope

        # a null result is exactly what a 204 No Content delete returns - nothing to surface,
        # the delete succeeded. Any unexpected non-null body on a 2xx is ignored the same way.
        if ($null -eq $data)
        {
            Write-Verbose (("Site {0} deleted.") -f $targetId)
            return
        }# if the endpoint returned nothing (204 No Content)
    }# process
}# function Remove-DpxSite
###########
#endregion
###########
