###########
#region ### Get-DpxDirectoryService # CMDLETDESCRIPTION : Gets directory services from the Delinea Platform identity API :
###########
function Get-DpxDirectoryService
{
    <#
    .SYNOPSIS
    Get the directory services (identity sources) configured on the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to get the directory services configured on a connected Delinea Platform instance - for example Active Directory, Entra ID, a Federated Directory Service, or the built-in Delinea Directory. It requires an existing, valid $DPXCEConnection to exist.

    This cmdlet makes a single call to the identity Core/GetDirectoryServices endpoint - the endpoint returns every directory service on the tenant in one response, with no paging to walk. The Platform exposes no documented "directory service by id" endpoint, so -DirectoryServiceId filters client-side against each returned directoryServiceUuid.

    Each result is a DpxDirectoryService object (PSTypeName 'Delinea.Platform.Identity.DirectoryService') carrying the service's display name, name, description, status, tenant id, directoryServiceUuid, and the per-service-type extras (Forest on AD services, EntraTenantId/Uuid/PrimaryDomain on Entra ID services).

    .INPUTS
    System.String
    You can pipe an object with an Id property to this cmdlet; the value binds to -DirectoryServiceId by property name.

    .OUTPUTS
    `DpxDirectoryService`
    This cmdlet outputs one DpxDirectoryService object per directory service the endpoint returns, filtered by -DirectoryServiceId when supplied.

    .EXAMPLE
    ```powershell
    Get-DpxDirectoryService
    ```
    This will get every directory service configured on the connected Platform instance.

    .EXAMPLE
    ```powershell
    Get-DpxDirectoryService -DirectoryServiceId 6e88d3f4-3a1d-4a2e-bb0e-9e5c8f57a9e0
    ```
    This will get only the directory service with that uuid.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-15
    - Version: 1.2.0
    - Prerequisites: An active $DPXCEConnection
    - Permissions: Depends on the target endpoint.

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding()]
    param
    (
        # Return only the directory service with this uuid (client-side filter; or piped in by property name).
        [Parameter(Mandatory = $false, ValueFromPipelineByPropertyName = $true, HelpMessage = "Return only the directory service with this uuid.")]
        [Alias('Id')]
        [System.String]$DirectoryServiceId
    )

    process
    {
        Write-Verbose ("Get-DpxDirectoryService invoked. DirectoryServiceId=[{0}]." -f $DirectoryServiceId)

        # The identity Core/GetDirectoryServices endpoint returns the whole list in one call - it takes no paging
        # parameters, and the Platform exposes no documented by-id directory service endpoint, so a single GET covers
        # every case and -DirectoryServiceId filters client-side below. The live response is the UI Query Response
        # envelope ({ Count, FullCount, Columns, Results[] }) with each service in Results[].Row, though the OpenAPI
        # spec documents Result as a bare array - the unwrap below accepts both shapes.
        $data = Invoke-DpxAPI -APICall 'identity/api/Core/GetDirectoryServices' -Method GET

        # surface an API error object instead of iterating on it
        if ($data -is [DPXCEException])
        {
            return $data
        }# if the call returned an error envelope

        # a null result means the tenant returned no configured services; note @($null) has one element,
        # so guard before the foreach or a single empty DpxDirectoryService would be emitted
        if ($null -eq $data)
        {
            return
        }# if the endpoint returned nothing

        # Normalize the response to a flat list of row objects. The OpenAPI spec documents Result as a bare array of
        # service objects; live tenants instead wrap each service as Results[].Row under the UI Query Response envelope.
        # Test for the array shape FIRST - PowerShell member enumeration (.Results) on a plain array returns a
        # non-null empty collection, so the envelope check would swallow a documented bare-array response.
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
        }# UI Query Response wrapper shape (verified live)
        else
        {
            $rows.Add($data)
        }# single object shape

        $needle = $null
        $filterId = $PSBoundParameters.ContainsKey('DirectoryServiceId')
        if ($filterId)
        {
            $needle = $DirectoryServiceId.ToLower()
        }# normalize the id filter once

        # emit each directory service; a plain foreach (not Where-Object) keeps this as ordinary script execution
        foreach ($row in $rows)
        {
            $keep = $true

            if ($filterId)
            {
                $uuid = $row.directoryServiceUuid
                if ($null -eq $uuid -or $uuid.ToLower() -ne $needle)
                {
                    $keep = $false
                }# if this service is not the requested id
            }# if -DirectoryServiceId is bound

            if ($keep)
            {
                [DpxDirectoryService]::new($row)
            }# if this service should be emitted
        }# foreach returned directory service
    }# process
}# function Get-DpxDirectoryService
###########
#endregion
###########
