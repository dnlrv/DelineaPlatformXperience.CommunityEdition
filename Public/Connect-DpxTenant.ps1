###########
#region ### global:Connect-DpxTenant # Connects the user to a Platform Instance :
###########
function Connect-DpxTenant
{
    <#
    .SYNOPSIS
    Connect to a Delinea Platform instance.

    .DESCRIPTION
    Establishes a session against a Delinea Platform tenant and stores the connection in global
    variables for the current PowerShell session. All other DPXCE cmdlets reuse this connection.

    Two authentication flows are supported:

      - Interactive (default): supply -User. The tenant is queried for its authentication challenges
        and each mechanism is answered. This covers plain username/password and MFA (text answers and
        out-of-bounds challenges). When the tenant is federated (SAML/OIDC), a browser popup opens to
        redirect the user to their identity provider; MFA handled at the IdP needs no further input.
        The popup drives on the Edge WebView2 Runtime plus three WebView2 SDK assemblies from the
        Microsoft.Web.WebView2 NuGet package; run Install-DpxWebView2Dependencies once to install them
        per-user under %LOCALAPPDATA%\Dpxce\Dependencies.

      - OAuth2: supply -Client and -Secret to obtain a bearer token non-interactively via the
        documented client_credentials grant.

    .INPUTS
    None
    You can't pipe objects into this cmdlet.

    .OUTPUTS
    `System.Object`
    This cmdlet outputs a short confirmation once connected. The connection is stored in global
    variables that exist for this session only.

    .EXAMPLE
    ```powershell
    Connect-DpxTenant -Url yourtenant.delinea.app -User user@domain.com
    ```
    This cmdlet will attempt an interactive connection to yourtenant.delinea.app as user@domain.com. You will
    be prompted for the password and any MFA challenge the tenant requires.

    .EXAMPLE
    ```powershell
    Connect-DpxTenant -Url yourtenant.delinea.app -Client svc-api@domain.com -Secret '***'
    ```
    This cmdlet will obtain a bearer token non-interactively from the documented client_credentials
    grant and connect to yourtenant.delinea.app.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-11-24
    - Version: 1.1
    - Prerequisites: None
    - Permissions: None required.

    .COMPONENT
    DelineaPlatformXperience

    .LINK
    [Original author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding(DefaultParameterSetName = 'Interactive')]
    param
    (
        # Enter the url to connect to, for example yourtenant.delinea.app.
        [Parameter(Mandatory = $true, Position = 0, HelpMessage = "Specify the URL to use for the connection (e.g. yourtenant.delinea.app).")]
        [System.String]$Url,

        # Enter the user name to connect as, for example user@domain.com. Interactive authentication flow.
        [Parameter(Mandatory = $true, ParameterSetName = 'Interactive', HelpMessage = "Specify the user name to connect as (e.g. user@domain.com).")]
        [System.String]$User,

        # Enter the OAuth2 client identifier to use for the bearer-token flow (for a service user, its username).
        [Parameter(Mandatory = $true, ParameterSetName = 'OAuth2', HelpMessage = "Specify the OAuth2 client identifier (service-user username).")]
        [System.String]$Client,

        # Enter the OAuth2 client secret to use for the bearer-token flow (for a service user, its password), can be plain text or a SecureString object.
        [Parameter(Mandatory = $true, ParameterSetName = 'OAuth2', HelpMessage = "Specify the OAuth2 client secret (service-user password).")]
        [Object]$Secret,

        # Enter the OAuth2 scope to claim a token for. Defaults to xpmheadless.
        [Parameter(Mandatory = $false, ParameterSetName = 'OAuth2', HelpMessage = "Specify the OAuth2 scope to request.")]
        [ValidateSet('xpmheadless')]
        [System.String]$Scope = 'xpmheadless'
    )

    Write-Verbose ("Connect-DpxTenant invoked. Parameter set: [{0}]." -f $PSCmdlet.ParameterSetName)

    # set TLS 1.2 for all REST calls made during this connection
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Write-Verbose "Enforced TLS 1.2 (SecurityProtocol = Tls12) for REST calls."

    # normalize the url (strip any scheme) so the pod host name is bare
    if ($Url.ToLower().StartsWith("https://"))
    {
        $Url = $Url.Substring(8)
    }# if the url started with https://
    elseif ($Url.ToLower().StartsWith("http://"))
    {
        $Url = $Url.Substring(7)
    }# if the url started with http://
    Write-Verbose ("Normalized pod host: [{0}]." -f $Url)

    # delete any existing connection cache for this session
    $Global:DPXCEConnection = $null
    $Global:DPXCESessionInformation = $null
    Write-Verbose "Cleared any existing session cache (DPXCEConnection, DPXCESessionInformation)."

    # if the OAuth2 bearer-token flow was used
    if ($PSCmdlet.ParameterSetName -eq 'OAuth2')
    {
        Write-Verbose ("Using OAuth2 parameter set. Requesting bearer token via client_credentials grant (scope: {0})." -f $Scope)

        # a SecureString secret (e.g. from Get-StoredCredential) must be marshaled to plaintext
        # before it becomes the client_secret; binding it to a [string] yields the type name instead.
        $secretText = $Secret
        if ($Secret -is [System.Security.SecureString])
        {
            $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secret)
            try
            {
                $secretText = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
            }# try read the plaintext
            finally
            {
                [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
            }# finally free the native buffer holding the plaintext copy
        }# if the secret arrived as a SecureString

        # obtain the bearer token from the documented token endpoint
        $token = Get-DpxOAuthToken -Url $Url -Client $Client -Secret $secretText -Scope $Scope
        Write-Verbose "Bearer token acquired from the token endpoint."

        # finalize the connection with the bearer token
        Set-DPXCESession -PodFqdn $Url -AccessToken $token.access_token -User $Client
        Write-Verbose ("Connection established for [{0}]." -f $Client)
        return
    }# if ($PSCmdlet.ParameterSetName -eq 'OAuth2')

    # interactive flow
    Write-Verbose ("Using Interactive parameter set for user [{0}]." -f $User)
    Write-Host ("Connecting to Delinea Platform (https://{0}) as {1}`n" -f $Url, $User)

    # start the authentication session and discover the challenges
    Write-Verbose "Starting authentication session (StartAuthentication)."
    $startResult = Invoke-DpxStartAuthentication -Url $Url -User $User
    Write-Verbose ("StartAuthentication returned. TenantId [{0}], SessionId [{1}]." -f $startResult.TenantId, $startResult.SessionId)

    # federation is signaled by an IdpRedirectUrl on one of the challenge MECHANISMS (not the top-level
    # Result). A federated mechanism reports AnswerType StartOob with Name FEDERATEDAUTH, so it must be
    # branched here before the generic challenge loop tries to answer it.
    $federationMechanism = $null
    foreach ($fedChallenge in $startResult.Challenges)
    {
        foreach ($fedMechanism in @($fedChallenge.Mechanisms))
        {
            if ($fedMechanism.PSObject.Properties.Name -contains 'IdpRedirectUrl' -and $fedMechanism.IdpRedirectUrl)
            {
                $federationMechanism = $fedMechanism
                break
            }# if this mechanism carries an IdpRedirectUrl
        }# foreach ($fedMechanism in $fedChallenge.Mechanisms)
        if ($federationMechanism)
        {
            break
        }# if a federated mechanism was found in this challenge
    }# foreach ($fedChallenge in $startResult.Challenges)

    if ($federationMechanism)
    {
        Write-Verbose "Federation (SAML/OIDC) detected via mechanism IdpRedirectUrl; driving the interactive IdP popup."
        Write-Host "`nA browser window will open for your organization's sign-in. Complete the login (including any MFA handled by your identity provider); the window closes automatically once authentication succeeds.`n"

        # clear any debug stashes from a previous attempt so the capture reflects only this one
        $script:DPXCEFederationChallengeDebug = $null
        $script:DPXCEFederationHandoffDebug = $null

        # open the popup, let the user authenticate at the IdP, harvest the federation callback, then
        # replay it across the tenant federation broker. The finally below always stashes a redacted debug
        # capture from whatever was produced, so a failed attempt still leaves a report for Copy-DpxFederationDebug.
        $challenge = $null
        $connectionResult = $null
        try
        {
            $challenge = Invoke-DpxFederationChallenge -IdpRedirectUrl $federationMechanism.IdpRedirectUrl
            $connectionResult = Invoke-DpxFederationHandoff -Url $Url -CallBackUrl $challenge.CallBackUrl
        }# try the federated challenge and handoff
        finally
        {
            # build the capture from whatever survived, even when the attempt threw
            try
            {
                $challengeDebug = if ($challenge) { $challenge.Debug } else { $script:DPXCEFederationChallengeDebug }
                $handoffDebug = if ($connectionResult) { $connectionResult.Debug } else { $script:DPXCEFederationHandoffDebug }
                $Global:DPXCELastFederationDebug = New-DpxFederationDebugCapture -Challenge $challengeDebug -Handoff $handoffDebug -Connection @{ Url = $Url; User = $User }
            }# try to build the capture
            catch { Write-Warning "Federation debug capture skipped: $($_.Exception.Message)" }
        }# try / finally so the capture survives a failure

        # finalize the connection the same way the non-federated path does
        Set-DPXCESession -PodFqdn ($connectionResult.PodFqdn -replace '/identity', '') -AccessToken $connectionResult.OAuthTokens.access_token -User $connectionResult.User -CustomerId $startResult.TenantId
        return
    }# if a federated mechanism was detected

    # answer every challenge the tenant returned
    foreach ($challenge in $startResult.Challenges)
    {
        Write-Verbose "Processing next authentication challenge."

        # select a mechanism when more than one is offered
        $mechanism = $challenge.Mechanisms
        if (@($mechanism).Count -gt 1)
        {
            Write-Verbose ("{0} mechanism(s) offered for this challenge." -f @($mechanism).Count)
            Write-Host "`n[Available mechanisms]"
            $mechanismIndex = 1
            foreach ($mechanismOption in $mechanism)
            {
                Write-Host ("{0} - {1}" -f $mechanismIndex++, $mechanismOption.PromptSelectMech)
            }# foreach ($mechanismOption in $mechanism)
            $selection = Read-Host "Please select a mechanism [1]"
            if ([System.String]::IsNullOrEmpty($selection))
            {
                # default selection is 1
                $selection = 1
            }# if no selection was made
            # parse the selection; reject non-numeric and out-of-range (incl. 0/negative) with one message
            $selectionIdx = 0
            if (-not [int]::TryParse([string]$selection, [ref]$selectionIdx) -or $selectionIdx -lt 1 -or $selectionIdx -gt @($mechanism).Count)
            {
                Write-Verbose ("Invalid mechanism selection [{0}] of [{1}] options." -f $selection, @($mechanism).Count)
                throw 'Invalid mechanism selection. Authentication challenge aborted.'
            }# if the selection was not a valid 1..N index
            $mechanism = $mechanism[$selectionIdx - 1]
        }# if more than one mechanism was offered
        else
        {
            $mechanism = @($mechanism)[0]
        }

        # answer the mechanism according to its answer type
        Write-Verbose ("Answering mechanism [{0}] (AnswerType: {1})." -f $mechanism.MechanismId, $mechanism.AnswerType)
        $authResult = $null
        switch ($mechanism.AnswerType)
        {
            'Text'
            {
                # prompt for the answer as a secure string, then convert it for the request body
                $secureAnswer = Read-Host $mechanism.PromptMechChosen -AsSecureString
                $answer = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureAnswer))
                $authResult = Invoke-DpxAdvanceAuthentication -Url $Url -TenantId $startResult.TenantId -SessionId $startResult.SessionId -MechanismId $mechanism.MechanismId -Action 'Answer' -Answer $answer
            }# 'Text'
            'StartTextOob'
            {
                Write-Verbose "Starting out-of-bounds (OOB) challenge (StartOOB)."
                # start the out-of-bounds challenge, then answer with the code if one is pending
                $authResult = Invoke-DpxAdvanceAuthentication -Url $Url -TenantId $startResult.TenantId -SessionId $startResult.SessionId -MechanismId $mechanism.MechanismId -Action 'StartOOB'
                if ($authResult.Summary -eq 'OobPending')
                {
                    Write-Verbose "OOB code pending; awaiting user entry."
                    $oobAnswer = Read-Host 'Enter the code then press <enter> to finish authentication'
                    $authResult = Invoke-DpxAdvanceAuthentication -Url $Url -TenantId $startResult.TenantId -SessionId $startResult.SessionId -MechanismId $mechanism.MechanismId -Action 'Answer' -Answer $oobAnswer
                }# if the OOB answer is still pending
            }# 'StartTextOob'
            default
            {
                Write-Verbose ("Unsupported mechanism answer type: [{0}]." -f $mechanism.AnswerType)
                throw ("Unsupported mechanism answer type: " + $mechanism.AnswerType)
            }# default
        }# switch ($mechanism.AnswerType)

        Write-Verbose ("Challenge result summary: [{0}]." -f $authResult.Summary)

        # when a challenge completes successfully, finalize the connection
        if ($authResult.Summary -eq 'LoginSuccess')
        {
            $accessToken = $authResult.OAuthTokens.access_token
            Write-Verbose ("LoginSuccess. Finalizing connection for user [{0}]." -f $authResult.User)
            Set-DPXCESession -PodFqdn ($authResult.PodFqdn -replace '/identity', '') -AccessToken $accessToken -User $authResult.User -CustomerId $startResult.TenantId
            return
        }# if ($authResult.Summary -eq 'LoginSuccess')
    }# foreach ($challenge in $startResult.Challenges)

    # if we get here, no challenge reported LoginSuccess
    Write-Verbose "Authentication did not complete; no challenge returned LoginSuccess."
    throw 'Authentication did not complete successfully. Check the response for details.'
}# function Connect-DpxTenant
###########
