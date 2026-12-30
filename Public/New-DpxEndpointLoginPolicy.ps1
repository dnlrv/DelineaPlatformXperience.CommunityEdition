###########
#region ### New-DpxEndpointLoginPolicy # CMDLETDESCRIPTION : Creates an Endpoint Login access policy on the Policy Services surface :
###########
function New-DpxEndpointLoginPolicy
{
    <#
    .SYNOPSIS
    Create an Endpoint Login access policy on the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to create an Endpoint Login access policy - the policy that grants enrolled users and groups login access (plus MFA and session recording as configured) to registered endpoints and collections. It requires an existing, valid $DPXCEConnection to exist.

    The cmdlet builds the documented PolicyCreatedPayload and POSTs it to the policy-services api/Policy endpoint. The create is asynchronous (202 { operationId, status: Started }); the module polls api/status until the operation completes, then returns the created policy as a DpxPolicy.

    The enforcement-point Policy Library is resolved from the tenant catalog - a User-level library whose exact name key is plc.endpoint-login-platform-agent-policy-name (the Platform Agent variant; the catalog also carries a non-agent twin for the Privilege Control Agent, which these cmdlets do not target). Pass -LibraryId to pin a specific library instead (the escape hatch when the catalog is ambiguous). The MFA and session-recording rules are resolved from the rule library catalog, scoped to the resolved policy library.

    Endpoint Login is the only enforcement point of the three policy cmdlets that exposes MFA pass-through; use -PassThrough with the Require MFA rule to pick the scope (SameSourceAndTarget, SameSource, SameTarget, or Never). The Require MFA rule can also be gated by risk score with -RiskScore (critical, high, medium, low, unknown - the last is the GUI's N/A checkbox).

    .OUTPUTS
    `DpxPolicy`
    The created Endpoint Login policy, or a DPXCEException when a call fails.

    .EXAMPLE
    ```powershell
    New-DpxEndpointLoginPolicy -Name 'Sales Endpoints' -SubjectGroupId 11111111-1111-4111-8111-111111111111 -TargetCollectionId 22222222-2222-4222-8222-222222222222
    ```
    This will create an Active Endpoint Login policy granting the subject group login access to the target collection, with no rules attached.

    .EXAMPLE
    ```powershell
    New-DpxEndpointLoginPolicy -Name 'Sales Endpoints' -SubjectGroupId 11111111-1111-4111-8111-111111111111 -TargetCollectionId 22222222-2222-4222-8222-222222222222 -RequireMfa -AuthProfileId 11111111-aaaa-4bbb-8ccc-dddddddddddd -PassThrough SameSourceAndTarget -RecordSession
    ```
    This will create an Active Endpoint Login policy with the Require MFA rule (pass-through for same source and target), and the Record Session rule attached.

    .EXAMPLE
    ```powershell
    New-DpxEndpointLoginPolicy -Name 'Sales Endpoints' -RequireMfa -AuthProfileId 11111111-aaaa-4bbb-8ccc-dddddddddddd -RiskScore critical,high,medium,low,unknown
    ```
    This will create an Active Endpoint Login policy whose Require MFA rule is gated by every risk score level (critical, high, medium, low, and N/A).

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-29
    - Version: 1.4.0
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
        # Display name for the new policy.
        [Parameter(Mandatory = $true, Position = 0, HelpMessage = "Name for the new access policy.")]
        [System.String]$Name,

        # Description for the new policy.
        [Parameter(Mandatory = $false)]
        [System.String]$Description,

        # Enabled state of the new policy. Default Active.
        [Parameter(Mandatory = $false)]
        [ValidateSet('Active', 'Disabled')]
        [System.String]$Status = 'Active',

        # Subject user ids (subject.userIds) to grant as policy subjects.
        [Parameter(Mandatory = $false)]
        [System.String[]]$SubjectUserId,

        # Subject group ids (subject.groupIds) to grant as policy subjects.
        [Parameter(Mandatory = $false)]
        [System.String[]]$SubjectGroupId,

        # Target collection ids (target.groupIds) this policy applies to. Endpoint Login
        # targets collections, which the Platform carries as target groups.
        [Parameter(Mandatory = $false)]
        [System.String[]]$TargetCollectionId,

        # Add the Require MFA rule to this policy.
        [Parameter(Mandatory = $false)]
        [Switch]$RequireMfa,

        # The auth profile uuid the MFA rule references (sent as the rule's taskId). Required
        # with -RequireMfa. Get it from the Platform UI, or from Get-DpxAuthProfile -IdOnly.
        [Parameter(Mandatory = $false)]
        [System.String]$AuthProfileId,

        # MFA pass-through scope on the Require MFA rule (passThroughOptions). Only the
        # Endpoint Login enforcement point exposes this option. Values mirror the four Platform
        # GUI choices: SameSourceAndTarget (If Same Source and Target), SameSource (If Same
        # Source), SameTarget (If Same Target), Never. All four were confirmed against live
        # create captures (2026-12-30) - Never is sent as a literal value, not an omission.
        # Requires -RequireMfa.
        [Parameter(Mandatory = $false)]
        [ValidateSet('SameSourceAndTarget', 'SameSource', 'SameTarget', 'Never')]
        [System.String]$PassThrough,

        # Risk score levels that gate the Require MFA rule (MFA rule data riskScore). The
        # Platform GUI shows these as Critical, High, Medium, Low, and N/A; the wire values
        # are lowercase and the N/A checkbox sends 'unknown' (capture-verified 2026-12-30).
        # All levels can be selected together - nothing is mutually exclusive. Requires
        # -RequireMfa; when unbound the riskScore key is omitted, matching the Platform's
        # default of not gating MFA by risk.
        [Parameter(Mandatory = $false)]
        [ValidateSet('critical', 'high', 'medium', 'low', 'unknown')]
        [System.String[]]$RiskScore,

        # Add the Record Session rule to this policy.
        [Parameter(Mandatory = $false)]
        [Switch]$RecordSession,

        # Explicit Policy Library id, bypassing catalog resolution (escape hatch).
        [Parameter(Mandatory = $false)]
        [Alias('LibraryId')]
        [System.String]$PolicyLibraryId
    )

    process
    {
        Write-Verbose ("New-DpxEndpointLoginPolicy invoked. Name=[{0}] Status=[{1}]." -f $Name, $Status)

        # MFA rule consistency: the rule needs a task id, and a bare task id is meaningless
        if ($RequireMfa -and -not $AuthProfileId)
        {
            throw 'The -RequireMfa switch requires -AuthProfileId. Provide the auth profile task id the MFA rule references.'
        }# if the MFA rule was requested without a task id
        if ($AuthProfileId -and -not $RequireMfa)
        {
            throw 'The -AuthProfileId parameter requires -RequireMfa. Add the MFA rule or drop the profile id.'
        }# if a profile id was supplied without the rule
        if ($PassThrough -and -not $RequireMfa)
        {
            throw 'The -PassThrough parameter requires -RequireMfa. Add the MFA rule or drop the pass-through scope.'
        }# if a pass-through scope was supplied without the rule
        if ($RiskScore -and -not $RequireMfa)
        {
            throw 'The -RiskScore parameter requires -RequireMfa. Add the MFA rule or drop the risk score levels.'
        }# if risk score levels were supplied without the rule

        # create gate: confirm before any network call. Under -WhatIf ShouldProcess returns
        # false, so the cmdlet exits before resolving libraries or touching the API.
        if (-not $PSCmdlet.ShouldProcess($Name, 'Create Endpoint Login access policy'))
        {
            return
        }# if the create was not confirmed

        # resolve the enforcement-point library: the User-level Platform Agent library whose
        # exact name key is plc.endpoint-login-platform-agent-policy-name (action 'Login');
        # -PolicyLibraryId is the escape hatch
        $resolveArgs = @{
            ExpectedName      = 'plc.endpoint-login-platform-agent-policy-name'
            ExpectedActionId  = 'Login'
            Label             = 'Endpoint Login Platform Agent'
        }
        if ($PSBoundParameters.ContainsKey('PolicyLibraryId'))
        {
            $resolveArgs['LibraryId'] = $PolicyLibraryId
        }# if a library id was pinned

        $library = Resolve-DpxPolicyLibrary @resolveArgs

        # surface a resolution failure instead of building a body without a library
        if ($library -is [DPXCEException])
        {
            return $library
        }# if the library could not be resolved

        Write-Verbose ("Endpoint Login library resolved to [{0}] ([{1}])." -f $library.Id, $library.DisplayName)

        # build the rego rules in the order the Platform emits them: session recording first,
        # then MFA. Rule rego library ids resolve from the catalog, scoped to this library.
        $rules = New-Object System.Collections.Generic.List[object]

        if ($RecordSession)
        {
            $recordingId = Resolve-DpxRegoLibrary -Kind Rule -Category 'Audit' -PolicyLibraryId $library.Id -Label 'Record Session rule'
            if ($recordingId -is [DPXCEException])
            {
                return $recordingId
            }# if the rule could not be resolved

            $recordingData = @{ recording = 'required' } | ConvertTo-Json -Compress
            $rules.Add(@{
                regoLibraryId = $recordingId
                data          = $recordingData
            })
        }# if recording was requested

        if ($RequireMfa)
        {
            $mfaRuleId = Resolve-DpxRegoLibrary -Kind Rule -Category 'AccessMode' -PolicyLibraryId $library.Id -Label 'Require MFA rule'
            if ($mfaRuleId -is [DPXCEException])
            {
                return $mfaRuleId
            }# if the rule could not be resolved

            # MFA rule data mirrors the Platform wizard exactly: the task id, pass-through
            # scope when one is requested, risk score levels when one is requested, and
            # password required. riskScore carries lowercase wire values (unknown = the GUI's
            # N/A checkbox), confirmed against a live all-five capture (2026-12-30).
            $mfaData = @{
                mfaSectionEnabled      = $true
                taskId                 = $AuthProfileId
                authPassThroughEnabled = $true
                requirePassword        = $true
            }
            if ($PassThrough)
            {
                $mfaData.passThroughOptions = $PassThrough
            }# if a pass-through scope was requested
            if ($RiskScore)
            {
                $mfaData.riskScore = @($RiskScore)
            }# if risk score levels were requested

            $mfaDataJson = $mfaData | ConvertTo-Json -Compress
            $rules.Add(@{
                regoLibraryId = $mfaRuleId
                data          = $mfaDataJson
            })
        }# if MFA was requested

        # assemble the documented PolicyCreatedPayload body
        $subjectGroupIds = @()
        if ($PSBoundParameters.ContainsKey('SubjectGroupId'))
        {
            $subjectGroupIds = @($SubjectGroupId)
        }# if subject groups were supplied
        $subjectUserIds = @()
        if ($PSBoundParameters.ContainsKey('SubjectUserId'))
        {
            $subjectUserIds = @($SubjectUserId)
        }# if subject users were supplied
        $targetCollectionIds = @()
        if ($PSBoundParameters.ContainsKey('TargetCollectionId'))
        {
            $targetCollectionIds = @($TargetCollectionId)
        }# if target collections were supplied

        $body = @{
            libraryId  = $library.Id
            level      = 'User'
            name       = $Name
            status     = $Status
            actionId   = 'Login'
            target     = @{
                instanceIds = @()
                groupIds    = $targetCollectionIds
            }
            subject    = @{
                userIds  = $subjectUserIds
                groupIds = $subjectGroupIds
            }
            rego       = @{
                conditions = New-Object System.Collections.Generic.List[object]
                rules      = $rules
            }
            task       = @{
                remediation = New-Object System.Collections.Generic.List[object]
                pre         = New-Object System.Collections.Generic.List[object]
                post        = New-Object System.Collections.Generic.List[object]
            }
            targets    = $null
            subjects   = $null
        }
        if ($PSBoundParameters.ContainsKey('Description'))
        {
            $body.description = $Description
        }# if a description was supplied

        Save-DpxPolicy -Body $body -Name $Name
    }# process
}# function New-DpxEndpointLoginPolicy
###########
#endregion
###########
