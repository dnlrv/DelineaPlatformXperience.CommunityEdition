###########
#region ### Get-DpxRulesLibrary # CMDLETDESCRIPTION : Gets Rule Library entries from the Platform Policy Services surface :
###########
function Get-DpxRulesLibrary
{
    <#
    .SYNOPSIS
    Get the rule library (the Rego rules available to attach to policies) on the connected instance.

    .DESCRIPTION
    This cmdlet provides an easy way to get the Delinea Platform Policy Services rule library entries - the Rego rules available to attach to policies. It requires an existing, valid $DPXCEConnection to exist.

    The api/RuleLibrary/list endpoint is the only documented rule library endpoint and returns every rule Sieve-paginated (Page / PageSize query parameters), with each page submitted to the async queue and resolved through the module's async envelope resolver, which polls api/Status until the page resolves to { items, totalCount }. This cmdlet walks it page by page. The Platform exposes no documented rule-by-id endpoint, so -RuleId filters client-side against each returned rule id, and -Name filters client-side against each returned rule's raw name key or its derived display name.

    Each result is a DpxRuleLibrary object (PSTypeName 'Delinea.Platform.PolicyServices.RuleLibrary') carrying the rule id, external id, name, display name, description, category, the Rego content and its json schema, and the availability flags. The Name field is the platform's localization key (for example plc.multi-factor-authentication); DisplayName is the title-cased English name derived from that key. Rule names that are not localization keys pass through unchanged.

    .INPUTS
    None
    You can't pipe objects into this cmdlet.

    .OUTPUTS
    `DpxRuleLibrary`
    One or more DpxRuleLibrary objects, filtered by -RuleId or -Name when supplied.

    .EXAMPLE
    ```powershell
    Get-DpxRulesLibrary
    ```
    This will get every rule library entry on the connected Platform instance (auto-paged).

    .EXAMPLE
    ```powershell
    Get-DpxRulesLibrary -RuleId 6e88d3f4-3a1d-4a2e-bb0e-9e5c8f57a9e0
    ```
    This will get the single rule with that id (client-side filter, since the Platform exposes no documented rule-by-id endpoint).

    .EXAMPLE
    ```powershell
    Get-DpxRulesLibrary -Name MFA
    ```
    This will get every rule whose name contains "MFA" (case-insensitive, client-side).

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-23
    - Version: 1.3.2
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
        # Return only the rule with this id (client-side filter; no documented rule-by-id endpoint exists).
        [Parameter(Mandatory = $false, Position = 0)]
        [Alias('Id')]
        [System.String]$RuleId,

        # Filter rules by a case-insensitive contains match on the name (client-side).
        [Parameter(Mandatory = $false)]
        [System.String]$Name,

        # Page size for the list walk. Default 100.
        [Parameter(Mandatory = $false)]
        [System.Int32][ValidateRange(1, [System.Int32]::MaxValue)]$Take = 100,

        # First page the auto-page walk starts from. Default 1 (walk every page).
        [Parameter(Mandatory = $false)]
        [System.Int32][ValidateRange(1, [System.Int32]::MaxValue)]$Page = 1
    )

    Write-Verbose ("Get-DpxRulesLibrary invoked. RuleId=[{0}] Name=[{1}]." -f $RuleId, $Name)

    # Walk the Sieve-paginated list endpoint page by page and collect the rules. The list submits each page
    # to the async queue, so every page call goes through Invoke-DpxPolicyAPI, which resolves the envelope
    # to { items, totalCount } and lets the walk stop on a short page or past totalCount.
    $rules = New-Object System.Collections.Generic.List[object]
    $page = [System.Int32]$Page
    do
    {
        $data = Invoke-DpxPolicyAPI -APICall ("api/RuleLibrary/list?Page={0}&PageSize={1}" -f $page, $Take) -Method GET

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
            $rules.Add([DpxRuleLibrary]::new($row))
        }# foreach returned rule

        Write-Verbose ("List page [{0}] returned [{1}] row(s); totalCount [{2}]." -f $page, $rows.Count, $total)

        # stop on a short page (no more data) or once we've walked past what totalCount reports
        if ($rows.Count -lt $Take)
        {
            break
        }# if short page
        if (($null -ne $total) -and (($page * $Take) -ge $total)) { break }
        $page += 1
    } while ($true)

    # Client-side filters: -RuleId is an exact case-insensitive match on the rule id, -Name a case-insensitive
    # contains match on the name. The Platform exposes no documented rule-by-id endpoint, and the established
    # finding on the live tenant is that name filters are not applied server-side for policies, so both run
    # here in one pass. A plain foreach (not Where-Object) keeps this as ordinary script execution.
    $filterId = $PSBoundParameters.ContainsKey('RuleId')
    $idNeedle = $null
    if ($filterId)
    {
        $idNeedle = $RuleId.ToLower()
    }# normalize the id filter once
    $filterName = $PSBoundParameters.ContainsKey('Name')
    $nameNeedle = $null
    if ($filterName)
    {
        $nameNeedle = $Name.ToLower()
    }# normalize the name filter once

    $matched = New-Object System.Collections.Generic.List[object]
    foreach ($rule in $rules)
    {
        $keep = $true

        if ($filterId)
        {
            $ruleId = $rule.Id
            if ($null -eq $ruleId -or $ruleId.ToLower() -ne $idNeedle)
            {
                $keep = $false
            }# if this rule is not the requested id
        }# if -RuleId is bound
        if ($keep -and $filterName)
        {
            $rawMatch = ($null -ne $rule.Name -and $rule.Name.ToLower().Contains($nameNeedle))
            $dispMatch = ($null -ne $rule.DisplayName -and $rule.DisplayName.ToLower().Contains($nameNeedle))
            if (-not $rawMatch -and -not $dispMatch)
            {
                $keep = $false
            }# if neither the raw key nor the display name contains the filter value
        }# if -Name is bound

        if ($keep)
        {
            $matched.Add($rule)
        }# if this rule should be emitted
    }# foreach collected rule
    $rules = $matched

    # emit the filtered rules
    foreach ($rule in $rules)
    {
        $rule
    }# emit each rule
}# function Get-DpxRulesLibrary
###########
#endregion
###########
