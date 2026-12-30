###########
#region ### Get-DpxAuthProfile # CMDLETDESCRIPTION : Gets Authentication Profiles from the Delinea Platform identity API :
###########
function Get-DpxAuthProfile
{
    <#
    .SYNOPSIS
    Get the authentication profiles configured on the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to get the authentication profiles configured on a connected Delinea Platform instance - the login challenge sets users must pass to sign in. It requires an existing, valid $DPXCEConnection to exist.

    With no parameters this cmdlet makes a single call to the identity api/AuthProfile/GetProfileList endpoint - the endpoint returns every profile on the tenant in one response, with no paging to walk. Use -AuthProfileId to get one profile by its uuid from the api/AuthProfile/GetProfile endpoint. The Platform exposes no documented name-based endpoint, so -Name filters client-side against each returned profile name.

    Each result is a DpxAuthProfile object (PSTypeName 'Delinea.Platform.Identity.AuthProfile') carrying the profile's uuid, name, description, validity duration in minutes, the selected authentication mechanisms, and any additional data.

    .INPUTS
    None
    You can't pipe objects into this cmdlet.

    .OUTPUTS
    `DpxAuthProfile`
    This cmdlet outputs one DpxAuthProfile object per authentication profile the endpoint returns, filtered by -AuthProfileId or -Name when supplied. With -IdOnly, one System.String per profile carrying just the uuid.

    .EXAMPLE
    ```powershell
    Get-DpxAuthProfile
    ```
    This will get every authentication profile configured on the connected Platform instance.

    .EXAMPLE
    ```powershell
    Get-DpxAuthProfile -AuthProfileId 6e88d3f4-3a1d-4a2e-bb0e-9e5c8f57a9e0
    ```
    This will get the single authentication profile with that uuid.

    .EXAMPLE
    ```powershell
    Get-DpxAuthProfile -Name OTP -IdOnly
    ```
    This will get the uuids of every authentication profile whose name contains "OTP" (case-insensitive, client-side).

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-23
    - Version: 1.4.0
    - Prerequisites: An active $DPXCEConnection
    - Permissions: Depends on the target endpoint.

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding(DefaultParameterSetName = 'All')]
    param
    (
        # Return only the authentication profile with this uuid (ByUuid set).
        [Parameter(Mandatory = $true, ParameterSetName = 'ByUuid', Position = 0, HelpMessage = "Return only the authentication profile with this uuid.")]
        [Alias('Id', 'Uuid')]
        [System.String]$AuthProfileId,

        # Return only the authentication profile's uuid instead of the DpxAuthProfile object.
        [Parameter(Mandatory = $false, HelpMessage = "Emit only the authentication profile uuid.")]
        [Switch]$IdOnly,

        # Filter profiles by a case-insensitive contains match on the name (client-side).
        [Parameter(ParameterSetName = 'All')]
        [System.String]$Name
    )

    process
    {
        Write-Verbose ("Get-DpxAuthProfile invoked. Parameter set [{0}]. AuthProfileId=[{1}] Name=[{2}]." -f $PSCmdlet.ParameterSetName, $AuthProfileId, $Name)

        # ByUuid: GET the single profile by its uuid; All: GET every profile in one call.
        # Both endpoints are documented synchronous GETs, so the call goes straight through
        # Invoke-DpxAPI with no surface helper or async envelope to resolve.
        if ($PSCmdlet.ParameterSetName -eq 'ByUuid')
        {
            $data = Invoke-DpxAPI -APICall ("identity/api/AuthProfile/GetProfile?uuid={0}" -f $AuthProfileId) -Method GET
        }# ByUuid
        else
        {
            $data = Invoke-DpxAPI -APICall 'identity/api/AuthProfile/GetProfileList' -Method GET
        }# All

        # surface an API error object instead of iterating on it
        if ($data -is [DPXCEException])
        {
            return $data
        }# if the call returned an error envelope

        # a null result means the tenant returned no configured profiles; note @($null) has one element,
        # so guard before the foreach or a single empty DpxAuthProfile would be emitted
        if ($null -eq $data)
        {
            return
        }# if the endpoint returned nothing

        # Normalize the response to a flat list of profile objects. The OpenAPI spec documents both
        # endpoints as a bare array of AuthProfile objects; the same surface also defines the
        # { success, result: [...] } RestResponse envelope, and sibling identity endpoints return the
        # UI Query Response wrapper ({ Results: [{ Row }] }) instead of what the spec documents. Test
        # for the array shape FIRST - PowerShell member enumeration (.Results) on a plain array returns
        # a non-null empty collection, so the envelope check would swallow a bare-array response.
        $rows = New-Object System.Collections.Generic.List[object]
        if ($data -is [array])
        {
            foreach ($row in $data)
            {
                $rows.Add($row)
            }# foreach row
        }# bare array shape (documented)
        elseif ($null -ne $data.Results)
        {
            foreach ($result in $data.Results)
            {
                if ($null -ne $result.Row)
                {
                    $rows.Add($result.Row)
                }# if this result carries a row object
            }# foreach result
        }# UI Query Response wrapper shape
        else
        {
            $rows.Add($data)
        }# single object shape

        $needle = $null
        $filterName = $PSBoundParameters.ContainsKey('Name')
        if ($filterName)
        {
            $needle = $Name.ToLower()
        }# normalize the name filter once

        # emit each profile; a plain foreach (not Where-Object) keeps this as ordinary script execution
        foreach ($row in $rows)
        {
            $keep = $true

            if ($filterName)
            {
                $profileName = $row.name
                if ($null -eq $profileName -or -not $profileName.ToLower().Contains($needle))
                {
                    $keep = $false
                }# if this profile's name does not contain the filter value
            }# if -Name is bound

            if ($keep)
            {
                $profile = [DpxAuthProfile]::new($row)
                if ($IdOnly)
                {
                    $profile.Uuid
                }# if only the profile uuid is requested
                else
                {
                    $profile
                }# if the full profile is requested
            }# if this profile should be emitted
        }# foreach returned authentication profile
    }# process
}# function Get-DpxAuthProfile
###########
#endregion
###########
