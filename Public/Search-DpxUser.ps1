###########
#region ### Search-DpxUser # CMDLETDESCRIPTION : Searches users across all directory services on the documented entities surface :
###########
function Search-DpxUser
{
    <#
    .SYNOPSIS
    Search users across all directory services of the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to search users across every directory service - for example "find the user whose UPN is user@domain.com wherever they live". It requires an existing, valid $DPXCEConnection to exist.

    The cmdlet calls the documented identity/api/entities/users endpoint once. The endpoint's directoryUuid parameter defaults to all directories, so a single call spans every directory service - no per-directory looping is required. The filter query parameter matches a starts-with pattern against the user's name or display name, so a full UPN (user@domain.com) matches exactly while a mid-string fragment will not.

    Each result is a DpxSubject object (PSTypeName 'Delinea.Platform.PolicyServices.Subject') with Id set to the identity UUID, Name to the user's UPN, Type to 'User', SubType to the source directory service, and ContainingGroupIds populated from the user's effective groups. Use -IdOnly to emit just the UUID strings, which makes the cmdlet composable with the access-policy New cmdlets:

    New-DpxEndpointLoginPolicy -Name MyEndpointLoginPolicy -SubjectUserId (Search-DpxUser -Name user@domain.com -IdOnly) ...

    .INPUTS
    None
    You can't pipe objects into this cmdlet.

    .OUTPUTS
    `DpxSubject`
    One DpxSubject per matching user, or one System.String per user when -IdOnly is used.

    .EXAMPLE
    ```powershell
    Search-DpxUser -Name user@domain.com
    ```
    This will search every directory service for a user whose name or display name starts with "user@domain.com" and return each match as a DpxSubject.

    .EXAMPLE
    ```powershell
    Search-DpxUser -Name user@domain.com -IdOnly
    ```
    This will return just the identity UUID strings of the matching users, ready to bind into -SubjectUserId of an access-policy New cmdlet.

    .EXAMPLE
    ```powershell
    Search-DpxUser -Name daniel -DirectoryServiceId 123e4567-e89b-12d3-a456-426614174000
    ```
    This will search only the directory service with that uuid for users whose name or display name starts with "daniel".

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-30
    - Version: 1.4.0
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
        # Search term(s): one or more starts-with patterns matched against the user's name or
        # display name. Each supplied name is searched in turn; identical principals matched by
        # more than one name are emitted once.
        [Parameter(Mandatory = $true, Position = 0, HelpMessage = "User name or display name to search for.")]
        [Alias('User')]
        [System.String[]]$Name,

        # Return only the identity UUID strings instead of DpxSubject objects.
        [Parameter(Mandatory = $false, HelpMessage = "Emit only the identity UUID strings.")]
        [Switch]$IdOnly,

        # Limit the search to a single directory service uuid (optional; default all).
        [Parameter(Mandatory = $false, HelpMessage = "Limit the search to one directory service.")]
        [Alias('DirectoryServiceUuid', 'DirectoryServiceId')]
        [System.String]$DirectoryUuid
    )

    process
    {
        Write-Verbose ("Search-DpxUser invoked. NameCount=[{0}] IdOnly=[{1}]." -f @($Name).Count, $IdOnly.IsPresent)

        # collect emitted identity ids so a principal matched by multiple name patterns is
        # returned only once across this invocation (Name is not pipeline-bound, so process
        # runs once per call and the set is naturally scoped to one invocation)
        $emittedIds = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)

        foreach ($namePattern in $Name)
        {
            Write-Verbose ("Searching [users] for [{0}]." -f $namePattern)

            $querySplat = @{
                Collection = 'users'
                Filter     = $namePattern
            }
            if ($PSBoundParameters.ContainsKey('DirectoryUuid'))
            {
                $querySplat['DirectoryUuid'] = $DirectoryUuid
            }# if the search is scoped to one directory

            $rows = @(Invoke-DpxEntitySearch @querySplat)

            # surface an API error object instead of iterating on it
            if ($rows.Count -eq 1 -and $rows[0] -is [DPXCEException])
            {
                return $rows[0]
            }# if the call returned an error envelope

            foreach ($row in $rows)
            {
                # skip a principal already emitted by an earlier name pattern
                if ($emittedIds.Contains([System.String]$row.Uuid))
                {
                    continue
                }# if this principal was already returned

                # build the subject with an explicit mapping: the entity row carries Uuid/Name/
                # DirectoryServiceName, while DpxSubject declares Id/Name/Type/SubType and the
                # effective groups. A hashtable cannot be passed to the class ctor (Set-DpxEntityData
                # reads PSObject.Properties, which on a hashtable lists collection members, not
                # keys), so assign the empty-constructed subject field by field instead.
                $subject = [DpxSubject]::new()
                $subject.Id      = [System.String]$row.Uuid
                $subject.Name    = [System.String]$row.Name
                $subject.Type    = 'User'
                $subject.SubType = [System.String]$row.DirectoryServiceName
                $subject.ContainingGroupIds = @($row.EffectiveGroups)

                $emittedIds.Add([System.String]$row.Uuid) | Out-Null

                if ($IdOnly)
                {
                    $subject.Id
                }# if only the identity id is requested
                else
                {
                    $subject
                }# if the full subject is requested
            }# foreach returned user
        }# foreach name pattern
    }# process
}# function Search-DpxUser
###########
#endregion
###########
