###########
#region ### Remove-DpxAuthProfile # CMDLETDESCRIPTION : Deletes an Authentication Profile from the Delinea Platform identity API :
###########
function Remove-DpxAuthProfile
{
    <#
    .SYNOPSIS
    Delete an existing authentication profile from the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to delete an authentication profile on a connected Delinea Platform instance - the login challenge set a user must pass to sign in. It requires an existing, valid $DPXCEConnection to exist.

    This cmdlet calls the identity api/AuthProfile/DeleteProfile endpoint with the profile's uuid as a query parameter (POST; the endpoint also documents DELETE, but the module's API caller resolves this documented POST form). The endpoint reports the delete result as a boolean, so on success the cmdlet returns without emitting an object, like the standard Remove-* verb family.

    Because deletion is destructive, this cmdlet carries ConfirmImpact = 'High', so the default $ConfirmPreference prompts before any delete actually runs - an accidental remove always stops at the confirmation. -WhatIf and -Confirm are available through the same mechanism (SupportsShouldProcess): -WhatIf shows what would be deleted without calling the API, and a user who wants no prompt must pass -Confirm:$false deliberately.

    There are two ways to target the profile to delete, matching Set-DpxAuthProfile:
    - Pipe a DpxAuthProfile object (from Get-DpxAuthProfile) - its Uuid identifies the profile to delete.
    - Pass -AuthProfileId with the profile's uuid.

    -Name is deliberately NOT accepted to target a profile: names are not a reliable identity. Find by name with Get-DpxAuthProfile, then pipe the object or pass its uuid.

    .INPUTS
    DpxAuthProfile
    You can pipe a DpxAuthProfile object from Get-DpxAuthProfile to this cmdlet; its Uuid identifies the profile to delete and must be present.

    .OUTPUTS
    None
    This cmdlet returns no object on a successful delete, matching the Remove-* verb family. A rejected delete returns the API rejection envelope so scripts can see why.

    .EXAMPLE
    ```powershell
    Get-DpxAuthProfile -Name "Standard MFA" | Remove-DpxAuthProfile
    ```
    This will confirm (unless -Confirm:$false is passed) and then delete the profile named "Standard MFA".

    .EXAMPLE
    ```powershell
    Remove-DpxAuthProfile -AuthProfileId 6e88d3f4-3a1d-4a2e-bb0e-9e5c8f57a9e0 -Confirm
    ```
    This will explicitly confirm and then delete the profile with that uuid.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-24
    - Version: 1.3.4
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
        # The authentication profile to delete, usually piped from Get-DpxAuthProfile (ByObject set).
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, Position = 0, ParameterSetName = 'ByObject')]
        [DpxAuthProfile]$Profile,

        # The uuid of the profile to delete (ByUuid set).
        [Parameter(Mandatory = $true, Position = 0, ParameterSetName = 'ByUuid')]
        [Alias('Id', 'Uuid')]
        [System.String]$AuthProfileId
    )

    process
    {
        Write-Verbose ("Remove-DpxAuthProfile invoked. Parameter set [{0}]. AuthProfileId=[{1}]." -f $PSCmdlet.ParameterSetName, $AuthProfileId)

        # ByObject: the piped DpxAuthProfile must carry a uuid - a profile without one has no
        # identity to delete and means something went upstream (a fresh object, or an error).
        if ($PSCmdlet.ParameterSetName -eq 'ByObject')
        {
            if ([System.String]::IsNullOrEmpty($Profile.Uuid))
            {
                throw "Remove-DpxAuthProfile requires a profile with a Uuid to delete. The piped profile has none - get it with Get-DpxAuthProfile first."
            }# if the piped profile is not tied to an existing entity

            $targetUuid = $Profile.Uuid
            $targetName = $Profile.Name
        }# ByObject
        else
        {
            $targetUuid = $AuthProfileId
            $targetName = $AuthProfileId
        }# ByUuid

        # confirm before calling the delete endpoint. ConfirmImpact = 'High' makes this prompt
        # by default; under -WhatIf ShouldProcess returns false, so no API call is ever made.
        if (-not $PSCmdlet.ShouldProcess($targetName, ("Delete authentication profile {0}" -f $targetUuid)))
        {
            return
        }# if the user declined the ShouldProcess prompt / running under -WhatIf

        # DeleteProfile takes the uuid as a query parameter and is a documented synchronous
        # POST; the call goes straight through Invoke-DpxAPI with no surface helper.
        $data = Invoke-DpxAPI -APICall ("identity/api/AuthProfile/DeleteProfile?uuid={0}" -f $targetUuid) -Method POST

        # surface an API error object instead of treating it as a delete result
        if ($data -is [DPXCEException])
        {
            return $data
        }# if the call returned an error envelope

        # a null result means nothing came back to confirm the delete; do not index into it
        if ($null -eq $data)
        {
            return
        }# if the endpoint returned nothing

        # traverse the two response shapes the endpoint can return. Documented shape: a bare
        # boolean (true = deleted, false = delete did not happen). Sibling identity endpoints
        # also return the { success, message, ... } rejection envelope - surface that as-is.
        if ($data -is [bool])
        {
            if ($data)
            {
                Write-Verbose ("Authentication profile {0} deleted." -f $targetUuid)
                return
            }# if the delete succeeded
            return $data
        }# bare boolean shape (documented)

        if ($null -ne $data.PSObject.Properties['success'] -and -not $data.success)
        {
            return $data
        }# if the endpoint returned a rejection envelope
    }# process
}# function Remove-DpxAuthProfile
###########
#endregion
###########
