###########
#region ### New-DpxAuthProfile # CMDLETDESCRIPTION : Creates an Authentication Profile on the Delinea Platform identity API :
###########
function New-DpxAuthProfile
{
    <#
    .SYNOPSIS
    Create a new authentication profile on the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to create an authentication profile on a connected Delinea Platform instance - the login challenge set a user must pass to sign in. It requires an existing, valid $DPXCEConnection to exist.

    This cmdlet calls the identity api/AuthProfile/SaveProfile endpoint, the Platform's single documented save operation for authentication profiles. The endpoint behaves as an upsert: a body carrying a uuid updates the matching profile, a body without a uuid creates a new one. Because this cmdlet is the create path it never sends a uuid, so an existing profile can never be overwritten by it.

    The save is confirmed before it runs (SupportsShouldProcess), so under -WhatIf the cmdlet shows what would be created without calling the API. On success the saved profile's response - including its new uuid - is returned as a DpxAuthProfile object (PSTypeName 'Delinea.Platform.Identity.AuthProfile').

    .INPUTS
    None
    You can't pipe objects into this cmdlet.

    .OUTPUTS
    `DpxAuthProfile`
    This cmdlet outputs one DpxAuthProfile object describing the profile that was created, including the uuid the Platform assigned to it.

    .EXAMPLE
    ```powershell
    New-DpxAuthProfile -Name "Standard MFA" -DurationInMinutes 30 -Challenges @("Password", "Otp")
    ```
    This will create an authentication profile named "Standard MFA" that is valid for 30 minutes and requires both the Password and Otp mechanisms.

    .EXAMPLE
    ```powershell
    New-DpxAuthProfile -Name "Standard MFA" -Description "Default login for staff" -WhatIf
    ```
    This will show what the create would do without calling the API, since the cmdlet supports ShouldProcess.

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
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param
    (
        # The display name for the new authentication profile.
        [Parameter(Mandatory = $true, Position = 0, HelpMessage = "Name for the new authentication profile.")]
        [System.String]$Name,

        # A free-text description of the profile's purpose.
        [Parameter(Mandatory = $false)]
        [System.String]$Description,

        # How many minutes the profile's challenges stay valid for a signed-in user. The Platform
        # accepts only a fixed set of durations (5, 10, 15, 30 minutes; then 1, 2, 4, 8, 10, 12,
        # 25 hours); any other number is reinterpreted by the Platform as 0 minutes. Value 0
        # (the default) means no passthrough duration - the Platform applies its own default.
        [Parameter(Mandatory = $false)]
        [ValidateSet(0, 5, 10, 15, 30, 60, 120, 240, 480, 600, 720, 1500)]
        [System.Int32]$DurationInMinutes = 0,

        # The authentication mechanisms this profile requires, e.g. Password, Otp, Fido.
        [Parameter(Mandatory = $false)]
        [System.String[]]$Challenges
    )

    process
    {
        Write-Verbose ("New-DpxAuthProfile invoked. Name=[{0}] DurationInMinutes=[{1}] Challenges=[{2}]." -f $Name, $DurationInMinutes, ($Challenges -join ', '))

        # confirm before calling the create endpoint. Under -WhatIf ShouldProcess returns
        # false here, so the cmdlet exits before building the body or touching the network.
        if (-not $PSCmdlet.ShouldProcess($Name, ("Create authentication profile")))
        {
            return
        }# if the user declined the ShouldProcess prompt / running under -WhatIf

        # Build the request body. The documented SaveProfile contract wraps the profile in a
        # 'settings' root object with PascalCase keys ({ settings: { Name, DurationInMinutes,
        # Challenges, Uuid, AdditionalData } }) - the legacy Centrify save shape this endpoint
        # kept. Sending the bare camelCase AuthProfile object makes the server dereference
        # body.settings on a null and fail with a NullReferenceException, so never flatten it.
        # Only bound parameters are sent inside settings, so an unset optional field is omitted
        # rather than sent as an empty value that could clobber a tenant default. No uuid is
        # ever included on this create path.
        $profileSettings = @{
            Name              = $Name
            DurationInMinutes = $DurationInMinutes
        }
        if ($PSBoundParameters.ContainsKey('Description'))
        {
            $profileSettings.Description = $Description
        }# if a description was supplied
        if ($PSBoundParameters.ContainsKey('Challenges'))
        {
            $profileSettings.Challenges = @($Challenges)
        }# if challenges were supplied

        $payload = @{
            settings = $profileSettings
        }

        # SaveProfile is a documented synchronous POST; the call goes straight through
        # Invoke-DpxAPI with no surface helper or async envelope to resolve.
        $data = Invoke-DpxAPI -APICall 'identity/api/AuthProfile/SaveProfile' -Method POST -Body ($payload | ConvertTo-Json -Depth 6)

        # surface an API error object instead of treating it as a saved profile
        if ($data -is [DPXCEException])
        {
            return $data
        }# if the call returned an error envelope

        # a null result means nothing came back to wrap; the save itself either succeeded
        # silently or was rejected with a non-throwing response
        if ($null -eq $data)
        {
            return
        }# if the endpoint returned nothing

        # SaveProfile's documented response envelope is { success, result: { AuthProfile } },
        # and Invoke-DpxAPI unwraps result on success. A 200 that carries success=false means
        # the save was rejected with a message, not a profile. Test property presence FIRST so
        # this guard cannot misfire on a bare profile (member enumeration on an object without
        # the property yields null, and on an array neither branch would be a stale profile).
        if ($null -ne $data.PSObject.Properties['success'] -and -not $data.success)
        {
            return $data
        }# if the endpoint returned a rejection envelope

        [DpxAuthProfile]::new($data)
    }# process
}# function New-DpxAuthProfile
###########
#endregion
###########
