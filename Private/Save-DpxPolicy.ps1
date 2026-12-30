###########
#region ### Save-DpxPolicy # CMDLETDESCRIPTION : Create a Policy through the Policy Services surface and wrap it as a DpxPolicy :
###########
function Save-DpxPolicy
{
    <#
    .SYNOPSIS
    Create a Policy on the Policy Services surface and return it as a DpxPolicy.

    .DESCRIPTION
    Private helper. The shared create seam for the access-policy New cmdlets: it takes the
    PolicyCreatedPayload body as a hashtable (built by the calling cmdlet), serializes it,
    POSTs it to the documented api/Policy endpoint, and returns the created policy wrapped
    as a DpxPolicy.

    The create is asynchronous: POST answers 202 with { operationId, status: Started }, and
    Invoke-DpxPolicyAPI polls api/Status/{operationId} (lowercase api/status/ on the wire,
    per the verified tenant contract) until the operation completes, then returns its .data
    - { policyId: Guid }. This sealer then GETs api/Policy/{policyId} (a synchronous by-id
    read in practice) and wraps that response.

    Returns a DpxPolicy on success, a DPXCEException on any failed call (surfaced, never
    swallowed), or nothing when an endpoint returns no payload.

    .OUTPUTS
    `DpxPolicy`
    The created policy on success, or a DPXCEException when a call fails.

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
        # The PolicyCreatedPayload body for the create call, built by the calling cmdlet.
        [Parameter(Mandatory = $true, Position = 0)]
        [System.Collections.Hashtable]$Body,

        # The policy name, used in verbosity and error text.
        [Parameter(Mandatory = $false)]
        [System.String]$Name
    )

    Write-Verbose ("Save-DpxPolicy invoked. Name=[{0}]." -f $Name)

    # serialize the body once; handles the nested sections and the pre-serialized rule data
    # strings (data fields are JSON-encoded strings inside the outer JSON, so a plain
    # ConvertTo-Json of the hashtable produces exactly the double-encoded contract)
    $payloadJson = $Body | ConvertTo-Json -Depth 8
    Write-Verbose ("Payload serialized. Length [{0}] bytes." -f $payloadJson.Length)

    # POST the create and let Invoke-DpxPolicyAPI resolve the async envelope to { policyId }.
    # It polls api/Status until the operation reaches a terminal state, so this returns the
    # resolved .data - not the raw 202 envelope.
    $created = Invoke-DpxPolicyAPI -APICall 'api/Policy' -Method POST -Body $payloadJson

    # surface an API error object instead of trying to wrap nothing
    if ($created -is [DPXCEException])
    {
        return $created
    }# if the call returned an error envelope

    # a null result means nothing came back to wrap
    if ($null -eq $created)
    {
        Write-Verbose "Create returned no payload; returning nothing."
        return
    }# if the endpoint returned nothing

    # the resolved envelope is { policyId: Guid }; without it there is nothing to fetch
    $policyId = $created.policyId
    if ([System.String]::IsNullOrWhiteSpace($policyId))
    {
        $msg = "Create operation resolved but carried no policyId."
        Write-Verbose $msg
        return (New-Object DPXCEException -ArgumentList $msg)
    }# if the resolved envelope lacked a policy id

    Write-Verbose ("Create resolved to policy [{0}]. Fetching the created policy." -f $policyId)

    # fetch the created policy by id and wrap it. The by-id endpoint answers synchronously
    # in practice (200 + full body), and Invoke-DpxPolicyAPI also handles a queued envelope,
    # so either path lands on the policy object.
    $policy = Invoke-DpxPolicyAPI -APICall ("api/Policy/{0}" -f $policyId) -Method GET

    # surface an API error object instead of wrapping a failed read
    if ($policy -is [DPXCEException])
    {
        return $policy
    }# if the call returned an error envelope

    # a null result means there is nothing to wrap
    if ($null -eq $policy)
    {
        return
    }# if the endpoint returned nothing

    [DpxPolicy]::new($policy)
}# function Save-DpxPolicy
###########
#endregion
###########
