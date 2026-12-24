###########
#region ### Set-DpxAuthProfile # CMDLETDESCRIPTION : Updates an Authentication Profile on the Delinea Platform identity API :
###########
function Set-DpxAuthProfile
{
    <#
    .SYNOPSIS
    Update an existing authentication profile on the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to update an authentication profile on a connected Delinea Platform instance - the login challenge set a user must pass to sign in. It requires an existing, valid $DPXCEConnection to exist.

    This cmdlet calls the identity api/AuthProfile/SaveProfile endpoint, the Platform's single documented save operation for authentication profiles. The endpoint behaves as an upsert: a body carrying a uuid updates the matching profile, a body without a uuid creates a new one. Because this cmdlet is the update path it always sends the profile's uuid, so it can never create a profile by accident - a piped profile without a uuid is rejected, not silently created.

    There are two ways to target the profile to update:
    - Pipe a DpxAuthProfile object (from Get-DpxAuthProfile) - its Uuid, Name, DurationInMinutes, Challenges and AdditionalData are the base state, and any -Name/-Description/-DurationInMinutes/-Challenges parameters you pass apply on top of it.
    - Pass -AuthProfileId to fetch the profile, apply your -Name/-Description/-DurationInMinutes/-Challenges overrides, and save the merged result.

    Either way, the base state comes from an existing profile and only the fields you override with parameters change - everything else is preserved. -Name is deliberately NOT accepted as a targeting selector: names are not a reliable identity, and renaming a profile on a name match could orphan the match. It is accepted only as an override that renames the targeted profile. Find by name with Get-DpxAuthProfile, then pipe the object or pass its uuid.

    A profile's Challenges are an array of challenge steps, each a comma-separated list of mechanisms, e.g. @("UP,OTP", "OATH,U2F") for a two-step profile where each step accepts either mechanism.

    .INPUTS
    DpxAuthProfile
    You can pipe a DpxAuthProfile object from Get-DpxAuthProfile to this cmdlet; its properties are the base state and must include a Uuid.

    .OUTPUTS
    `DpxAuthProfile`
    This cmdlet outputs one DpxAuthProfile object describing the saved profile.

    .EXAMPLE
    ```powershell
    $p = Get-DpxAuthProfile -Name "Standard MFA"
    $p.DurationInMinutes = 60
    $p | Set-DpxAuthProfile
    ```
    This will fetch the profile named "Standard MFA", change its validity window to 60 minutes, then save the change back to the Platform.

    .EXAMPLE
    ```powershell
    Get-DpxAuthProfile -Name "Standard MFA" | Set-DpxAuthProfile -DurationInMinutes 60
    ```
    This will pipe the profile named "Standard MFA" and override its validity window to 60 minutes (1 hour), keeping every other field just as the profile has it.

    .EXAMPLE
    ```powershell
    Get-DpxAuthProfile -Name "Standard MFA" | Set-DpxAuthProfile -Challenges @("UP,OTP", "OATH,U2F")
    ```
    This will replace the piped profile's challenge set with a new two-step set and save it.

    .EXAMPLE
    ```powershell
    Set-DpxAuthProfile -AuthProfileId 6e88d3f4-3a1d-4a2e-bb0e-9e5c8f57a9e0 -DurationInMinutes 120
    ```
    This will fetch that profile, change only its validity window to 120 minutes (2 hours), and save it.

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
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium', DefaultParameterSetName = 'ByObject')]
    param
    (
        # The authentication profile to update, usually piped from Get-DpxAuthProfile (ByObject set).
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, Position = 0, ParameterSetName = 'ByObject')]
        [DpxAuthProfile]$Profile,

        # The uuid of the profile to update (ByUuid set).
        [Parameter(Mandatory = $true, Position = 0, ParameterSetName = 'ByUuid')]
        [Alias('Id', 'Uuid')]
        [System.String]$AuthProfileId,

        # Override the profile display name (rename - never a targeting selector).
        [Parameter(Mandatory = $false, ParameterSetName = 'ByObject')]
        [Parameter(Mandatory = $false, ParameterSetName = 'ByUuid')]
        [System.String]$Name,

        # Override the profile description.
        [Parameter(Mandatory = $false, ParameterSetName = 'ByObject')]
        [Parameter(Mandatory = $false, ParameterSetName = 'ByUuid')]
        [System.String]$Description,

        # Override the validity window in minutes. The Platform accepts only a fixed set of
        # durations (5, 10, 15, 30 minutes; then 1, 2, 4, 8, 10, 12, 25 hours); any other number
        # is reinterpreted by the Platform as 0 minutes. Value 0 means no passthrough duration
        # (the Platform applies its own default); omitting the parameter leaves the profile's
        # current duration untouched, explicitly passing 0 resets it to the Platform default.
        [Parameter(Mandatory = $false, ParameterSetName = 'ByObject')]
        [Parameter(Mandatory = $false, ParameterSetName = 'ByUuid')]
        [ValidateSet(0, 5, 10, 15, 30, 60, 120, 240, 480, 600, 720, 1500)]
        [System.Int32]$DurationInMinutes = 0,

        # Override the challenge set: one entry per challenge step, each a comma-separated
        # mechanism list, e.g. @("UP,OTP", "OATH,U2F").
        [Parameter(Mandatory = $false, ParameterSetName = 'ByObject')]
        [Parameter(Mandatory = $false, ParameterSetName = 'ByUuid')]
        [System.String[]]$Challenges
    )

    process
    {
        Write-Verbose ("Set-DpxAuthProfile invoked. Parameter set [{0}]. AuthProfileId=[{1}]." -f $PSCmdlet.ParameterSetName, $AuthProfileId)

        # Resolve the base profile state. ByObject takes the piped DpxAuthProfile as-is; ByUuid
        # fetches the current profile. Overrides are applied on top after this block, so both
        # paths end with the same "base state + named changes" merge and a single save call.
        if ($PSCmdlet.ParameterSetName -eq 'ByObject')
        {
            # The piped profile must carry a uuid - a profile without one is a create, which
            # belongs to New-DpxAuthProfile, and creating by accident from an update cmdlet is
            # the one bug this cmdlet must not have.
            if ([System.String]::IsNullOrEmpty($Profile.Uuid))
            {
                throw "Set-DpxAuthProfile requires a profile with a Uuid to update. The piped profile has none - use New-DpxAuthProfile to create a fresh profile."
            }# if the piped profile is not tied to an existing entity

            $settings = @{
                Uuid              = $Profile.Uuid
                Name              = $Profile.Name
                DurationInMinutes = $Profile.DurationInMinutes
            }
            if ($null -ne $Profile.Description)
            {
                $settings.Description = $Profile.Description
            }# if the profile carries a description
            if ($null -ne $Profile.Challenges -and $Profile.Challenges.Count -gt 0)
            {
                $settings.Challenges = @($Profile.Challenges)
            }# if the profile carries challenges
            if ($null -ne $Profile.AdditionalData)
            {
                $settings.AdditionalData = $Profile.AdditionalData
            }# if the profile carries additional data
        }# ByObject
        else
        {
            # ByUuid: fetch the current profile so an override never blanks a field the user
            # did not name. The response may be a single object or a one-element array.
            $current = Invoke-DpxAPI -APICall ("identity/api/AuthProfile/GetProfile?uuid={0}" -f $AuthProfileId) -Method GET

            if ($current -is [DPXCEException])
            {
                return $current
            }# if the fetch returned an error envelope
            if ($null -eq $current)
            {
                return
            }# if the fetch returned nothing
            if ($current -is [array])
            {
                $current = $current[0]
            }# if the fetch returned an array

            $settings = @{
                Uuid              = $AuthProfileId
                Name              = $current.name
                DurationInMinutes = $current.durationInMinutes
            }
            if ($null -ne $current.description)
            {
                $settings.Description = $current.description
            }# if the fetched profile carries a description
            if ($null -ne $current.challenges -and @($current.challenges).Count -gt 0)
            {
                $settings.Challenges = @($current.challenges)
            }# if the fetched profile carries challenges
            if ($null -ne $current.additionalData)
            {
                $settings.AdditionalData = $current.additionalData
            }# if the fetched profile carries additional data
        }# ByUuid

        # apply the user's overrides on top of the base state (both parameter sets)
        if ($PSBoundParameters.ContainsKey('Name'))
        {
            $settings.Name = $Name
        }# if a name override was supplied
        if ($PSBoundParameters.ContainsKey('Description'))
        {
            $settings.Description = $Description
        }# if a description override was supplied
        if ($PSBoundParameters.ContainsKey('DurationInMinutes'))
        {
            $settings.DurationInMinutes = $DurationInMinutes
        }# if a duration override was supplied
        if ($PSBoundParameters.ContainsKey('Challenges'))
        {
            $settings.Challenges = @($Challenges)
        }# if a challenges override was supplied

        # confirm before calling the update endpoint. Under -WhatIf ShouldProcess returns false
        # here, so the write never fires; any read-only fetch for the ByUuid set already ran
        # because the preview needs the current state (and a GET changes nothing). The ByObject
        # set reaches this gate with no prior call at all.
        if (-not $PSCmdlet.ShouldProcess($settings.Name, ("Update authentication profile {0}" -f $settings.Uuid)))
        {
            return
        }# if the user declined the ShouldProcess prompt / running under -WhatIf

        # Build the documented request body: the profile lives inside a 'settings' root object
        # with PascalCase keys (the legacy Centrify save shape this endpoint kept). Sending the
        # bare camelCase AuthProfile object makes the server dereference body.settings on a null
        # and fail with a NullReferenceException, so never flatten it.
        $payload = @{ settings = $settings }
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

        # a 200 that carries success=false means the save was rejected with a message, not a
        # profile. Test property presence FIRST so this guard cannot misfire on a bare profile.
        if ($null -ne $data.PSObject.Properties['success'] -and -not $data.success)
        {
            return $data
        }# if the endpoint returned a rejection envelope

        [DpxAuthProfile]::new($data)
    }# process
}# function Set-DpxAuthProfile
###########
#endregion
###########
