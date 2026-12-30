###########
#region ### Search-DpxGroup # CMDLETDESCRIPTION : Searches groups across all directory services on the documented entities surface :
###########
function Search-DpxGroup
{
    <#
    .SYNOPSIS
    Search groups across all directory services of the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to search groups across every directory service - for example "find the group named Domain Admins wherever it lives". It requires an existing, valid $DPXCEConnection to exist.

    The cmdlet calls the documented identity/api/entities/groups endpoint once. The endpoint's directoryUuid parameter defaults to all directories, so a single call spans every directory service - no per-directory looping is required. The filter query parameter matches a starts-with pattern against the group's name or display name.

    Each result is a DpxSubject object (PSTypeName 'Delinea.Platform.PolicyServices.Subject') with Id set to the identity UUID, Name to the group name, Type to 'Group', and SubType to the source directory service. Use -IdOnly to emit just the UUID strings, which makes the cmdlet composable with the access-policy New cmdlets:

    New-DpxEndpointLoginPolicy -Name MyEndpointLoginPolicy -SubjectGroupId (Search-DpxGroup -Name "Domain Admins" -IdOnly) ...

    .INPUTS
    None
    You can't pipe objects into this cmdlet.

    .OUTPUTS
    `DpxSubject`
    One DpxSubject per matching group, or one System.String per group when -IdOnly is used.

    .EXAMPLE
    ```powershell
    Search-DpxGroup -Name "Domain Admins"
    ```
    This will search every directory service for a group whose name or display name starts with "Domain Admins" and return each match as a DpxSubject.

    .EXAMPLE
    ```powershell
    Search-DpxGroup -Name "Domain Admins" -IdOnly
    ```
    This will return just the identity UUID strings of the matching groups, ready to bind into -SubjectGroupId of an access-policy New cmdlet.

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
        # Search term(s): one or more starts-with patterns matched against the group's name or
        # display name. Each supplied name is searched in turn; identical principals matched by
        # more than one name are emitted once.
        [Parameter(Mandatory = $true, Position = 0, HelpMessage = "Group name or display name to search for.")]
        [Alias('Group')]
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
        Write-Verbose ("Search-DpxGroup invoked. NameCount=[{0}] IdOnly=[{1}]." -f @($Name).Count, $IdOnly.IsPresent)

        # collect emitted identity ids so a principal matched by multiple name patterns is
        # returned only once across this invocation (Name is not pipeline-bound, so process
        # runs once per call and the set is naturally scoped to one invocation)
        $emittedIds = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)

        foreach ($namePattern in $Name)
        {
            Write-Verbose ("Searching [groups] for [{0}]." -f $namePattern)

            $querySplat = @{
                Collection = 'groups'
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
                # DirectoryServiceName, while DpxSubject declares Id/Name/Type/SubType. A hashtable
                # cannot be passed to the class ctor (Set-DpxEntityData reads PSObject.Properties,
                # which on a hashtable lists collection members, not keys), so assign the
                # empty-constructed subject field by field instead.
                $subject = [DpxSubject]::new()
                $subject.Id      = [System.String]$row.Uuid
                $subject.Name    = [System.String]$row.Name
                $subject.Type    = 'Group'
                $subject.SubType = [System.String]$row.DirectoryServiceName
                $subject.ContainingGroupIds = @()

                $emittedIds.Add([System.String]$row.Uuid) | Out-Null

                if ($IdOnly)
                {
                    $subject.Id
                }# if only the identity id is requested
                else
                {
                    $subject
                }# if the full subject is requested
            }# foreach returned group
        }# foreach name pattern
    }# process
}# function Search-DpxGroup
###########
#endregion
###########
