###########
#region ### New-DpxGranularPrivilegePolicy # CMDLETDESCRIPTION : Creates a Granular Privilege access policy on the Policy Services surface :
###########
function New-DpxGranularPrivilegePolicy
{
    <#
    .SYNOPSIS
    Create a Granular Privilege access policy on the connected Delinea Platform instance.

    .DESCRIPTION
    This cmdlet provides an easy way to create a Granular Privilege access policy - the policy that grants enrolled users and groups elevation to a defined set of privileged commands on specific registered machines. It requires an existing, valid $DPXCEConnection to exist.

    The cmdlet builds the documented PolicyCreatedPayload and POSTs it to the policy-services api/Policy endpoint. The create is asynchronous (202 { operationId, status: Started }); the module polls api/status until the operation completes, then returns the created policy as a DpxPolicy.

    The enforcement-point Policy Library is resolved from the tenant catalog - a User-level library whose exact name key is plc.granular-privilege-elevation-platform-agent-policy-name (the Platform Agent variant; the catalog also carries a non-agent twin for the Privilege Control Agent, which these cmdlets do not target). The selected command groups become a command-group condition (rego.conditions entry referencing the GranularCommand condition library with data { groupIds: [...] }), and elevated work never rides a rego rule: the actionId + library is the grant, the condition selects the commands. Pass -LibraryId to pin a specific library instead (the escape hatch when the catalog is ambiguous).

    Like Local Admin, the wizard exposes no MFA pass-through option, so the MFA rule data never carries passThroughOptions.

    .OUTPUTS
    `DpxPolicy`
    The created Granular Privilege policy, or a DPXCEException when a call fails.

    .EXAMPLE
    ```powershell
    New-DpxGranularPrivilegePolicy -Name 'Sudo for Ops' -SubjectGroupId 11111111-1111-4111-8111-111111111111 -TargetCollectionId 22222222-2222-4222-8222-222222222222 -CommandGroupId 33333333-3333-4333-8333-333333333333
    ```
    This will create an Active Granular Privilege policy granting the subject group elevation to the command group's commands on the machines in the target collection.

    .EXAMPLE
    ```powershell
    New-DpxGranularPrivilegePolicy -Name 'Sudo for Ops' -SubjectGroupId 11111111-1111-4111-8111-111111111111 -TargetCollectionId 22222222-2222-4222-8222-222222222222 -CommandGroupId 33333333-3333-4333-8333-333333333333 -RequireMfa -AuthProfileId 11111111-aaaa-4bbb-8ccc-dddddddddddd -RecordSession
    ```
    This will create an Active Granular Privilege policy with the command-condition, the Require MFA rule, and the Record Session rule attached.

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

        # Target collection ids (target.groupIds) this policy applies to.
        [Parameter(Mandatory = $false)]
        [Alias('TargetCollection')]
        [System.String[]]$TargetCollectionId,

        # Command group ids whose commands this policy elevates. Each group becomes the
        # command-group condition (rego.conditions data { groupIds: [...] }). At least one
        # command group is expected; the payload carries whatever is supplied.
        [Parameter(Mandatory = $true, HelpMessage = "Command group id(s) to elevate.")]
        [System.String[]]$CommandGroupId,

        # Add the Require MFA rule to this policy.
        [Parameter(Mandatory = $false)]
        [Switch]$RequireMfa,

        # The auth profile uuid the MFA rule references (sent as the rule's taskId). Required
        # with -RequireMfa. Get it from the Platform UI, or from Get-DpxAuthProfile -IdOnly.
        [Parameter(Mandatory = $false)]
        [System.String]$AuthProfileId,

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
        Write-Verbose ("New-DpxGranularPrivilegePolicy invoked. Name=[{0}] Status=[{1}] CommandGroupId=[{2}]." -f $Name, $Status, ($CommandGroupId -join ', '))

        # MFA rule consistency: the rule needs a task id, and a bare task id is meaningless
        if ($RequireMfa -and -not $AuthProfileId)
        {
            throw 'The -RequireMfa switch requires -AuthProfileId. Provide the auth profile task id the MFA rule references.'
        }# if the MFA rule was requested without a task id
        if ($AuthProfileId -and -not $RequireMfa)
        {
            throw 'The -AuthProfileId parameter requires -RequireMfa. Add the MFA rule or drop the task id.'
        }# if a task id was supplied without the rule

        # create gate: confirm before any network call. Under -WhatIf ShouldProcess returns
        # false, so the cmdlet exits before resolving libraries or touching the API.
        if (-not $PSCmdlet.ShouldProcess($Name, 'Create Granular Privilege access policy'))
        {
            return
        }# if the create was not confirmed

        # resolve the enforcement-point library: the User-level Platform Agent library whose
        # exact name key is plc.granular-privilege-elevation-platform-agent-policy-name
        # (action 'Elevation'); -PolicyLibraryId is the escape hatch
        $resolveArgs = @{
            ExpectedName      = 'plc.granular-privilege-elevation-platform-agent-policy-name'
            ExpectedActionId  = 'Elevation'
            Label             = 'Granular Privilege Elevation Platform Agent'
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

        Write-Verbose ("Granular Privilege library resolved to [{0}] ([{1}])." -f $library.Id, $library.DisplayName)

        # build the command-group condition: a rego.conditions entry referencing the
        # GranularCommand condition library, with data { groupIds: [...] } serialized exactly
        # as the Platform emits it. Elevated work lives in the condition, NOT in a rule.
        $commandConditionId = Resolve-DpxRegoLibrary -Kind Condition -Category 'GranularCommand' -PolicyLibraryId $library.Id -Label 'command group condition'
        if ($commandConditionId -is [DPXCEException])
        {
            return $commandConditionId
        }# if the condition library could not be resolved

        $conditions = New-Object System.Collections.Generic.List[object]
        $conditionData = @{ groupIds = @($CommandGroupId) } | ConvertTo-Json -Compress
        $conditions.Add(@{
            regoLibraryId = $commandConditionId
            data          = $conditionData
        })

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

            # MFA rule data mirrors the Platform wizard for this enforcement point: task id,
            # auth pass-through enabled, password required. NEVER passThroughOptions - the
            # Elevation forms expose no pass-through option.
            $mfaData = @{
                mfaSectionEnabled      = $true
                taskId                 = $AuthProfileId
                authPassThroughEnabled = $true
                requirePassword        = $true
            }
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
            actionId   = 'Elevation'
            target     = @{
                instanceIds = @()
                groupIds    = $targetCollectionIds
            }
            subject    = @{
                userIds  = $subjectUserIds
                groupIds = $subjectGroupIds
            }
            rego       = @{
                conditions = $conditions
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
}# function New-DpxGranularPrivilegePolicy
###########
#endregion
###########
