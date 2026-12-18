###########
#region ### New-DpxPolicyOpError # CMDLETDESCRIPTION : Build a DPXCEException for a failed Policy async operation :
###########
function New-DpxPolicyOpError
{
    <#
    .SYNOPSIS
    Build a DPXCEException describing a failed Policy Services async operation.

    .DESCRIPTION
    A Policy Services read or write can finish in the Failed state without ever raising an HTTP error,
    so there is no HTTP exception to surface. This helper turns the failed operation's detail into a
    DPXCEException of the same shape the rest of the module returns, stashing the operationId and the
    detail so the caller can inspect them.

    .PARAMETER OperationId
    The async operation id that reported a failed status.

    .PARAMETER Detail
    The failure detail returned in the envelope's .data, if any.

    .OUTPUTS
    DPXCEException

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-12
    - Version: 1.0

    .COMPONENT
    DelineaPlatformXperience
    #>
    [CmdletBinding()]
    param
    (
        # The async operation id that reported a failed status.
        [Parameter(Mandatory = $true)]
        [System.String]$OperationId,

        # The failure detail from the envelope's .data, if any.
        [Parameter(Mandatory = $false)]
        [object]$Detail
    )

    $message = ("Policy async operation [{0}] reported a failed status." -f $OperationId)

    # include whatever detail the API returned so the caller can see why it failed
    if ($null -ne $Detail)
    {
        $detailText = $null
        if ($Detail -is [System.String])
        {
            $detailText = $Detail
        }# if the detail is a plain string
        else
        {
            $detailText = ($Detail | ConvertTo-Json -Depth 4 -Compress)
        }# otherwise serialize the detail object
        if (-not [System.String]::IsNullOrWhiteSpace($detailText))
        {
            $message += (" Detail: {0}" -f $detailText)
        }# if there is a usable detail string
    }# if detail present

    $e = New-Object DPXCEException -ArgumentList $message
    $e.AddData('OperationId', $OperationId)
    $e.AddData('Detail', $Detail)

    Write-Verbose ("Built policy async error for operation [{0}]." -f $OperationId)
    return $e
}# function New-DpxPolicyOpError
###########
#endregion
###########
