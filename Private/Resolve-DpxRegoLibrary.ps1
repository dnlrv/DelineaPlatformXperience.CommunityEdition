###########
#region ### Resolve-DpxRegoLibrary # CMDLETDESCRIPTION : Resolve the Rego Rule or Condition Library id for a policy create, or fail loudly :
###########
function Resolve-DpxRegoLibrary
{
    <#
    .SYNOPSIS
    Resolve the Rego Rule or Condition Library id a policy create payload must reference.

    .DESCRIPTION
    Private helper. Policy create payloads reference rules (MFA, recording) inside
    rego.rules and conditions (command groups) inside rego.conditions by their Rego
    library id (regoLibraryId). Those ids are tenant-scoped and never hardcoded in this
    module; instead this resolver looks them up in the documented catalogs:

      - api/RuleLibrary/list for rules (a DpxRuleLibrary row)
      - api/ConditionLibrary/list for conditions (a DpxRuleLibrary-shaped row; the
        ConditionLibrary contract carries the same id / name / category / policyLibraryIds
        fields, so the shared class wraps both)

    Each row carries policyLibraryIds - the set of policy types the Rego object may attach
    to. The resolver restricts candidates to those scoped for the resolved enforcement-point
    library (its policyLibraryIds contain the policy library id), then applies the category
    filter (for rules on the access-policy family: AccessMode and Audit - the live
    categories for Require MFA and Record Session; for the command-group condition:
    GranularCommand). When the scoped search finds nothing it retries by category
    alone, since some tenants may not populate policyLibraryIds on every list row.

    A single survivor returns its id; zero survivors return a DPXCEException that lists the
    catalog rows actually seen (id, name, display name, category, policyLibraryIds) so the
    caller can see this tenant's real categories and adjust the filter. Multiple survivors
    likewise list the candidates. Returns nothing when the catalog returns nothing at all.

    .OUTPUTS
    System.String
    The resolved Rego library id on success, or a DPXCEException when resolution fails.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-29
    - Version: 1.4.0
    - Prerequisites: An active $DPXCEConnection

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding()]
    param
    (
        # Which catalog to search: 'Rule' walks api/RuleLibrary/list, 'Condition' walks
        # api/ConditionLibrary/list.
        [Parameter(Mandatory = $true, Position = 0)]
        [ValidateSet('Rule', 'Condition')]
        [System.String]$Kind,

        # The Rego object's category (for example Mfa or Audit for rules, GranularCommand for
        # the command-group condition).
        [Parameter(Mandatory = $true, Position = 1)]
        [System.String]$Category,

        # The resolved enforcement-point Policy Library id; candidates should be scoped for it
        # (their policyLibraryIds contain this id). If nothing is scoped, the category alone
        # is used as a retry so tenants that omit policyLibraryIds still resolve.
        [Parameter(Mandatory = $true)]
        [System.String]$PolicyLibraryId,

        # Human label for the rule/condition, used in verbosity and error text.
        [Parameter(Mandatory = $false)]
        [System.String]$Label = $Category
    )

    Write-Verbose ("Resolve-DpxRegoLibrary invoked. Kind=[{0}] Category=[{1}] PolicyLibraryId=[{2}]." -f $Kind, $Category, $PolicyLibraryId)

    # pick the catalog surface to walk
    $surface = 'RuleLibrary'
    if ($Kind -eq 'Condition')
    {
        $surface = 'ConditionLibrary'
    }# if a condition is being resolved

    # first pass: match category AND scope to the policy type
    $byScope = Get-DpxRegoLibraryCandidate -Surface $surface -Category $Category -PolicyLibraryId $PolicyLibraryId -ScopeRequired $true

    # surface an API error object instead of treating it as a search result
    if ($byScope -is [DPXCEException])
    {
        return $byScope
    }# if the catalog walk failed

    # a scoped search that found no rows retries by category alone: some tenants may not
    # populate policyLibraryIds on every list row, and the category is the fallback key
    if ($byScope.Matched.Count -eq 0)
    {
        Write-Verbose "No scoped rego library matched; retrying the catalog by category alone."
        $byScope = Get-DpxRegoLibraryCandidate -Surface $surface -Category $Category -PolicyLibraryId $PolicyLibraryId -ScopeRequired $false

        # surface an API error object from the retry the same way
        if ($byScope -is [DPXCEException])
        {
            return $byScope
        }# if the retry failed
    }# if the scoped pass found nothing

    $catalogListing = New-Object System.Collections.Generic.List[string]
    foreach ($catalogEntry in $byScope.Catalog)
    {
        $policyIds = ''
        if ($null -ne $catalogEntry.PolicyLibraryIds)
        {
            $policyIds = ($catalogEntry.PolicyLibraryIds -join ', ')
        }# if the entry declares policy scoping
        if ([System.String]::IsNullOrWhiteSpace($policyIds))
        {
            $policyIds = '<none>'
        }# if no scoping is declared

        $catalogListing.Add(("{0} ({1}) [{2}] -> [{3}]" -f $catalogEntry.Id, $catalogEntry.DisplayName, $catalogEntry.Category, $policyIds))
    }# foreach catalog entry

    # exactly one survivor: return its id
    if ($byScope.Matched.Count -eq 1)
    {
        Write-Verbose ("Resolved {0} library [{1}] ([{2}])." -f $Kind, $byScope.Matched[0].Id, $byScope.Matched[0].DisplayName)
        return $byScope.Matched[0].Id
    }# if exactly one candidate

    if ($byScope.Matched.Count -eq 0)
    {
        $msg = ("No [{0}] library of category [{1}] is scoped for policy library [{2}]. {3} catalog rows on this tenant: {4}. Correct the category or investigate the catalog." -f $Kind, $Category, $PolicyLibraryId, $surface, ($catalogListing -join '; '))
        Write-Verbose $msg
        return (New-Object DPXCEException -ArgumentList $msg)
    }# if no candidate matched

    $msg = ("[{0}] {1} libraries match category [{2}] for policy library [{3}]: {4}. Refine the category filter." -f $byScope.Matched.Count, $Kind, $Category, $PolicyLibraryId, ($catalogListing -join '; '))
    Write-Verbose $msg
    return (New-Object DPXCEException -ArgumentList $msg)
}# function Resolve-DpxRegoLibrary

<#
    Get-DpxRegoLibraryCandidate
    Walks one rego catalog (RuleLibrary or ConditionLibrary) page by page, returning a
    result object with:
      - Matched : the rows whose category matches, optionally scoped to the policy library
                 via policyLibraryIds (when ScopeRequired)
      - Catalog : every row seen, for error context
    Plain function used by Resolve-DpxRegoLibrary; wraps each row in DpxRuleLibrary, which
    carries Id, Name, DisplayName, Category and PolicyLibraryIds.
#>
function Get-DpxRegoLibraryCandidate
{
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]$Surface,

        [Parameter(Mandatory = $true)]
        [System.String]$Category,

        [Parameter(Mandatory = $true)]
        [System.String]$PolicyLibraryId,

        [Parameter(Mandatory = $true)]
        [System.Boolean]$ScopeRequired
    )

    $matched = New-Object System.Collections.Generic.List[object]
    $catalog = New-Object System.Collections.Generic.List[object]
    $page = 1
    do
    {
        $data = Invoke-DpxPolicyAPI -APICall ("api/{0}/list?Page={1}&PageSize=100" -f $Surface, $page) -Method GET

        # surface an API error object instead of looping on it
        if ($data -is [DPXCEException])
        {
            return $data
        }# if the call returned an error envelope

        # anything null or not a pageable result means the walk is done
        if ($null -eq $data)
        {
            break
        }# if the endpoint returned nothing

        $rows = @($data.items)
        $total = $data.totalCount

        foreach ($row in $rows)
        {
            $entry = [DpxRuleLibrary]::new($row)

            # keep every row for the error context, but only count matching categories
            $catalog.Add($entry)

            # the Rego object must carry the requested category
            if ($entry.Category -ne $Category)
            {
                continue
            }# if the category does not match

            # scope to the policy type when required and the row reports its scoping
            if ($ScopeRequired)
            {
                $scoped = $false
                if ($null -ne $entry.PolicyLibraryIds)
                {
                    foreach ($policyLibraryId in $entry.PolicyLibraryIds)
                    {
                        if ([System.String]::Equals($policyLibraryId, $PolicyLibraryId, [System.StringComparison]::OrdinalIgnoreCase))
                        {
                            $scoped = $true
                        }# if this entry is scoped for the resolved library
                    }# foreach scoped policy library id
                }# if the entry declares its scoping

                if (-not $scoped)
                {
                    continue
                }# if the Rego object is not available for this policy type
            }# if a scoped match is required

            $matched.Add($entry)
        }# foreach entry

        Write-Verbose ("{0} list page [{1}] returned [{2}] row(s); totalCount [{3}]." -f $Surface, $page, $rows.Count, $total)

        # stop on a short page (no more data) or once we've walked past what totalCount reports
        if ($rows.Count -lt 100)
        {
            break
        }# if short page
        if (($null -ne $total) -and (($page * 100) -ge $total)) { break }
        $page += 1
    } while ($true)

    return @{
        Matched = $matched
        Catalog = $catalog
    }
}# function Get-DpxRegoLibraryCandidate
###########
#endregion
###########
