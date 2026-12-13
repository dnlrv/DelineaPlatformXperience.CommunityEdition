###########
#region ### Verify-DPXCEConnection # Check to ensure you are connected to the instance before proceeding.
###########
function Verify-DPXCEConnection
{
    <#
    .SYNOPSIS
    This function verifies you have an active connection to a Delinea Platform instance.

    .DESCRIPTION
    This function verifies you have an active connection to a Delinea Platform instance. It checks for the existence of a $DPXCEConnection
    variable to first check if a connection has been made, then it makes a lightweight, session-scoped SysInfo/GetMySession RestAPI call to confirm the connection is active and valid.
    This function will store a date and only check if the last attempt was made more than 5 minutes ago. If the last verify attempt occurred
    less than 5 minutes ago, the check is skipped and a valid connection is assumed. This is done to prevent an overabundance of probe calls to the
    Delinea Platform.

    .INPUTS
    None. You can't redirect or pipe input to this function.

    .OUTPUTS
    This function only throws an error if there is a problem with the connection.

    .EXAMPLE
    C:\PS> Verify-DPXCEConnection
    This function will not return anything if there is a valid connection. It will throw an exception if there is no connection, or an 
    expired connection.
    #>

    if ($DPXCEConnection -eq $null)
    {
        throw ("There is no existing `$DPXCEConnection. Please use Connect-DpxTenant to connect to your Delinea Platform Tenant. Exiting.")
    }
    else
    {
        Try
        {
            # check to see if the connection already has a recent verify stamp
            if ($DPXCEConnection.LastVerified)
            {
                # if it is, check to see if the current time is less than 5 minutes from the previous verify
                if ($(Get-Date).AddMinutes(-5) -lt $DPXCEConnection.LastVerified)
                {
                    # if it has been less than 5 minutes, assume we're still connected
                    return
                }
            }# if ($DPXCEConnection.LastVerified)
            
            $uri = ("https://{0}/identity/api/SysInfo/GetMySession" -f $global:DPXCEConnection.PodFqdn)

            # call SysInfo/GetMySession to confirm the session is still valid.
            # This is a documented, session-scoped probe: it requires a valid auth token,
            # so Invoke-RestMethod throws on a 401/403 (absent or expired session). Reaching
            # a populated response means both the Platform and this session are healthy.
            $SessionResponse = Invoke-RestMethod -Method GET -Uri $uri @global:DPXCESessionInformation

            # GetMySession has no Success flag; a 2xx response (no throw above) is the signal
            if ($null -ne $SessionResponse)
            {
                # stamp the connection with this check time to throttle future verifies
                $DPXCEConnection.LastVerified = (Get-Date)
                return
            }
            else
            {
                throw ("There is no active, valid Platform Tenant connection. Please use Connect-DpxTenant to re-connect to your Delinea Platform Tenant. Exiting.")
            }
        }# Try
        Catch
        {
            # An HTTP error status (e.g. 401) means the session is genuinely invalid.
            # Anything else - DNS, timeout, connection refused - is a transport problem
            # that re-connecting won't fix, so surface the real cause instead.
            if ($_.Exception -is [Microsoft.PowerShell.Commands.HttpResponseException])
            {
                throw "There is no active, valid Platform Tenant connection. Please use Connect-DpxTenant to re-connect to your Delinea Platform Tenant. Exiting."
            }# if the probe failed with an HTTP error status (auth/session expired)
            throw ("Could not reach the Platform to verify the connection: " + $_.Exception.Message)
        }# Catch
    }# else
}# function Verify-DPXCEConnection
#endregion
###########