###########
#region ### Invoke-DpxPolicyAPI # CMDLETDESCRIPTION : Invoke a Policy Services REST API endpoint and resolve the async envelope :
###########
function Invoke-DpxPolicyAPI
{
    <#
    .SYNOPSIS
    Invoke a Policy Services REST API endpoint and resolve its async envelope to data.

    .DESCRIPTION
    Every Policy Services endpoint lives under the policy-services surface and wraps its result in an
    async envelope ({ operationId, status, executionTime, data }). This helper scopes the call to that
    surface, makes it through Invoke-DpxAPI, and then resolves the envelope:

      - A direct payload (EvaluatePolicy, a Conduit secure-browser config, a no-body op) is returned as-is.
      - An envelope already in the Completed state returns its .data immediately.
      - An envelope in the Started state is polled against api/Status/{operationId} until it reaches
        Completed or Failed, then its .data is returned (or a DPXCEException on failure or timeout).

    Use -PassThru to skip polling and hand the operationId envelope back to the caller.

    .PARAMETER APICall
    The API path under the policy-services surface, for example "api/Policy/search".

    .PARAMETER Body
    The JSON Body payload to send with the call.

    .PARAMETER Method
    The HTTP method for the call. Default GET.

    .PARAMETER PollIntervalSec
    Seconds to wait between status polls while an async operation is still running. Default 2.

    .PARAMETER TimeoutSec
    Total seconds to wait for an async operation to reach a terminal state before giving up. Default 120.

    .PARAMETER PassThru
    Return the raw async envelope (operationId + status) instead of polling to completion.

    .PARAMETER KeepResponse
    Keep the full response object in $global:LastPlatformResponse after the call.

    .INPUTS
    None. You can't pipe objects into this cmdlet.

    .OUTPUTS
    System.Management.Automation.PSCustomObject
    The resolved payload (the envelope's .data), a direct response payload, or a DPXCEException on failure.

    .EXAMPLE
    Invoke-DpxPolicyAPI -APICall 'api/Policy/search' -Method POST -Body $sieveBody
    Searches policies and returns the resolved result set.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-12
    - Version: 1.0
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
        # API path under the policy-services surface, e.g. "api/Policy/search".
        [Parameter(Mandatory = $true, Position = 0, HelpMessage = "Policy Services API path to target.")]
        [System.String]$APICall,

        # JSON Body payload.
        [System.String]$Body,

        # Method to use on the call. Default GET.
        [Parameter(Mandatory = $false, HelpMessage = "Method to use on the Invoke-RestMethod.")]
        [ValidateSet("GET","POST","PATCH","OPTIONS","PUT","DELETE")]
        [System.String]$Method = "GET",

        # Seconds between status polls while an async operation is still running.
        [Parameter(Mandatory = $false, HelpMessage = "Seconds between async status polls.")]
        [System.Int32][ValidateRange(1, 60)]$PollIntervalSec = 2,

        # Total seconds to wait for an async operation before giving up.
        [Parameter(Mandatory = $false, HelpMessage = "Total seconds to wait for an async operation.")]
        [System.Int32][ValidateRange(1, 3600)]$TimeoutSec = 120,

        # Return the raw async envelope instead of polling to completion.
        [Parameter(Mandatory = $false, HelpMessage = "Return the raw async envelope instead of resolving it.")]
        [Switch]$PassThru,

        # Keep the full response object in $global:LastPlatformResponse after the call.
        [Parameter(Mandatory = $false, HelpMessage = 'Keep the full response in $global:LastPlatformResponse.')]
        [Switch]$KeepResponse
    )

    Write-Verbose ("Invoke-DpxPolicyAPI invoked. APICall=[{0}] Method=[{1}]." -f $APICall, $Method)

    # scope the call to the policy-services surface so a caller can never hit the wrong surface.
    # Invoke-DpxAPI verifies the connection (throttled to 5 min) and builds the auth-splatted URI.
    $scopedCall = ("policy-services/{0}" -f $APICall.TrimStart('/'))
    Write-Verbose ("Default parameter set: target URI path [{0}]." -f $scopedCall)

    # make the call through Invoke-DpxAPI (auth splat, URI build, DPXCEException on failure)
    $callSplat = @{ APICall = $scopedCall; Method = $Method }
    if ($PSBoundParameters.ContainsKey('Body'))
    {
        # redacted: log only the payload size, never the body contents (may hold secret values)
        Write-Verbose ("Body present. Length [{0}] bytes (payload not logged)." -f $Body.Length)
        $callSplat['Body'] = $Body
    }# if a body was supplied
    $result = Invoke-DpxAPI @callSplat -KeepResponse:$KeepResponse

    # a failed call surfaces as a DPXCEException; hand it back unchanged
    if ($result -is [DPXCEException])
    {
        Write-Verbose "Call returned a DPXCEException. Returning it to the caller."
        return $result
    }# if the call failed

    # a null result means the endpoint returned no payload; return it so the caller's null guard runs.
    # Guarding here keeps the envelope detection below from dereferencing $result.PSObject on a null.
    if ($null -eq $result)
    {
        Write-Verbose "Call returned no payload. Returning it to the caller."
        return $result
    }# if the call returned nothing

    # Resolve the async envelope. Two shapes appear on this surface:
    #   - a synchronous GetDataView for reads: { executionTime, data } with no operationId/status
    #   - an async envelope for queued work:   { operationId, status, data } (writes, some reads)
    # Detect both. A 'data' property means the payload is already in .data; an 'operationId' paired
    # with a known status means queued work (Completed/Failed inline, otherwise poll). A direct payload
    # (EvaluatePolicy, a Conduit config, a no-body op) has neither and passes through unchanged.
    $hasOpId     = $null -ne $result.PSObject.Properties['operationId']
    $hasData     = $null -ne $result.PSObject.Properties['data']
    $status      = $result.status
    $statusKnown = ($status -in 'Started', 'Completed', 'Failed')

    if (-not $hasOpId -and -not $hasData)
    {
        Write-Verbose "Response is a direct payload (no async envelope). Returning it to the caller."
        return $result
    }# if direct payload

    # -PassThru: hand the operationId envelope back without polling
    if ($PassThru -and $hasOpId)
    {
        Write-Verbose ("PassThru set. Returning async envelope for operation [{0}]." -f $result.operationId)
        return $result
    }# if PassThru

    # async operationId with a known status: resolve it (Completed/Failed inline, else poll)
    if ($hasOpId -and $statusKnown)
    {
        if ($status -eq 'Completed')
        {
            Write-Verbose ("Async operation [{0}] completed inline. Returning .data." -f $result.operationId)
            return $result.data
        }# if completed inline
        if ($status -eq 'Failed')
        {
            Write-Verbose ("Async operation [{0}] failed inline." -f $result.operationId)
            return (New-DpxPolicyOpError -OperationId $result.operationId -Detail $result.data)
        }# if failed inline
        # status Started: fall through to the poll loop below
    }# if async with a known status
    elseif ($hasData)
    {
        # synchronous GetDataView { executionTime, data } -> already complete
        Write-Verbose "Response is a synchronous GetDataView. Returning .data."
        return $result.data
    }# if synchronous envelope
    else
    {
        # an operationId but no resolvable status and no data: cannot resolve, pass through
        Write-Verbose "Response carries an operationId but no resolvable status or data. Returning it to the caller."
        return $result
    }# else

    # Started: poll api/Status/{operationId} until it reaches a terminal state
    $operationId = $result.operationId
    Write-Verbose ("Async operation [{0}] is [{1}]. Polling api/Status every {2}s (timeout {3}s)." -f $operationId, $status, $PollIntervalSec, $TimeoutSec)
    $deadline = [datetime]::Now.AddSeconds($TimeoutSec)
    while ($true)
    {
        Start-Sleep -Seconds $PollIntervalSec

        $poll = Invoke-DpxAPI -APICall ("policy-services/api/Status/{0}" -f $operationId) -Method GET
        if ($poll -is [DPXCEException])
        {
            Write-Verbose "Status poll returned a DPXCEException. Returning it to the caller."
            return $poll
        }# if the status poll failed

        switch ($poll.status)
        {
            'Completed'
            {
                Write-Verbose ("Async operation [{0}] completed after polling. Returning .data." -f $operationId)
                return $poll.data
            }# if completed
            'Failed'
            {
                Write-Verbose ("Async operation [{0}] failed after polling." -f $operationId)
                return (New-DpxPolicyOpError -OperationId $operationId -Detail $poll.data)
            }# if failed
        }# switch on status; any other value keeps polling

        if ([datetime]::Now -ge $deadline)
        {
            # the operation never reached a terminal state; surface a clear error carrying the operationId
            $msg = ("Policy async operation [{0}] did not complete within {1} second(s)." -f $operationId, $TimeoutSec)
            Write-Verbose $msg
            $e = New-Object DPXCEException -ArgumentList $msg
            $e.AddData('OperationId', $operationId)
            return $e
        }# if the operation timed out
    }# while polling
}# function Invoke-DpxPolicyAPI
###########
#endregion
###########
