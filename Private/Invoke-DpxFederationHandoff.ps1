###########
#region ### global:Invoke-DpxFederationHandoff # Completes the federated login after the callback is harvested :
###########
function Invoke-DpxFederationHandoff
{
    <#
    .SYNOPSIS
    Complete a federated (SAML/OIDC) login after the callback has been harvested.

    .DESCRIPTION
    Invoke-DpxFederationChallenge opens the popup, drives the IdP, and returns the federation
    callback URL (plus the harvested form inputs). This helper reads the session tokens
    (SessionId/MechanismId/ContinueToken) from that URL and replays them across the tenant's
    federation broker endpoints to finish the login and return the connection result
    (PodFqdn, OAuthTokens, User), which Connect-DpxTenant hands to Set-DPXCESession.

    .PARAMETER Url
    The tenant pod host name, for example yourtenant.delinea.app.

    .PARAMETER CallBackUrl
    The identity-federation/connect/authorize URL returned by Invoke-DpxFederationChallenge.

    .OUTPUTS
    The connection Result object from the final AdvanceAuthentication call.

    .NOTES
    UNOFFICIAL / reverse-engineered: the post-callback continuation below (callback GET, redirect
    POST, Reattach, Answer) is NOT in Delinea's documented platform API. It was recovered from the
    author's earlier working script and predates the /identity/api/... namespace move. Every call
    site is marked UNOFFICIAL. It has been transcribed to the current namespace and has since been
    run against live federated tenants in both SAML and OIDC IdP configurations, connecting
    successfully (2026-11-30). If a step breaks on a tenant, the shapes here are the first place to
    look.
    #>
    [CmdletBinding()]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]$Url,

        [Parameter(Mandatory = $true)]
        [System.String]$CallBackUrl
    )

    # the identity security endpoints expect this native-client marker
    $headers = @{ 'X-CENTRIFY-NATIVE-CLIENT' = 'true' }
    # the browser (WebView2) drove the IdP and landed on the platform continue page, which carries the
    # auth session tokens in its query. The earlier reverse-engineered flow re-hit the callback URL
    # server-side to obtain them, but this tenant's callback is the Angular /auth/continue SPA (no
    # harvestable form), so read the tokens straight from the harvested URL and reattach directly.

    # --- parse the session tokens the browser captured at the continue URL (UNOFFICIAL) ---
    $sessionId     = if ($CallBackUrl -match '[?&]SessionId=([^&]*)')     { $Matches[1] } else { '' }
    $mechanismId   = if ($CallBackUrl -match '[?&]MechanismId=([^&]*)')   { $Matches[1] } else { '' }
    $continueToken = if ($CallBackUrl -match '[?&]ContinueToken=([^&]*)') { $Matches[1] } else { '' }

    if ([string]::IsNullOrWhiteSpace($sessionId) -or [string]::IsNullOrWhiteSpace($mechanismId) -or [string]::IsNullOrWhiteSpace($continueToken))
    {
        throw ("Federation handoff failed: the harvested callback URL did not carry SessionId/MechanismId/ContinueToken. The tenant federation response did not match the expected /auth/continue shape. URL length [{0}]." -f $CallBackUrl.Length)
    }# if the harvested callback URL was missing the session tokens

    # --- Step 6 (UNOFFICIAL): reattach the auth session with the continue token. ---
    Write-Verbose "Federation handoff Step 6: AdvanceAuthentication Reattach."
    $debugCalls = [System.Collections.Generic.List[PSCustomObject]]::new()
    $reattachUrl = ("https://{0}/identity/api/Security/AdvanceAuthentication" -f $Url)
    $reattachBody = [PSCustomObject]@{ Action = 'Reattach'; Answer = $continueToken; MechanismId = $mechanismId; SessionId = $sessionId }
    $reattachResult = $null
    try
    {
        # UNOFFICIAL: reverse-engineered reattach call, current namespace
        $reattachResult = Invoke-RestMethod -Method Post -Uri $reattachUrl -Body ($reattachBody | ConvertTo-Json) -ContentType 'application/json' -Headers $headers
        $debugCalls.Add([PSCustomObject]@{ Step = 'Reattach'; Url = $reattachUrl; Body = $reattachBody; Outcome = 'Success'; Detail = $reattachResult.Summary })
    }# try the reattach call
    catch
    {
        $debugCalls.Add([PSCustomObject]@{ Step = 'Reattach'; Url = $reattachUrl; Body = $reattachBody; Outcome = 'Error'; Detail = $_.Exception.Message })
        $script:DPXCEFederationHandoffDebug = [PSCustomObject]@{ Calls = $debugCalls }
        throw ("Federation handoff failed at Step 6 (Reattach): " + $_.Exception.Message)
    }# catch the reattach call

    if (-not $reattachResult.Success)
    {
        $debugCalls.Add([PSCustomObject]@{ Step = 'Reattach'; Url = $reattachUrl; Body = $reattachBody; Outcome = 'Failure'; Detail = $reattachResult.Message })
        $script:DPXCEFederationHandoffDebug = [PSCustomObject]@{ Calls = $debugCalls }
        throw ("Federation handoff failed at Step 6 (Reattach): " + $reattachResult.Message)
    }# if the reattach call reported failure

    $reattachData = $reattachResult.Result
    $newSessionId = $reattachData.SessionId
    $newMechanismId = $reattachData.Challenges.Mechanisms.MechanismId

    # --- Step 7 (UNOFFICIAL): answer with an empty value to drive the session to LoginSuccess. ---
    Write-Verbose "Federation handoff Step 7: AdvanceAuthentication Answer."
    $answerUrl = ("https://{0}/identity/api/Security/AdvanceAuthentication" -f $Url)
    $answerBody = [PSCustomObject]@{ Action = 'Answer'; Answer = ''; MechanismId = $newMechanismId; SessionId = $newSessionId }
    $answerResult = $null
    try
    {
        # UNOFFICIAL: reverse-engineered final-answer call, current namespace
        $answerResult = Invoke-RestMethod -Method Post -Uri $answerUrl -Body ($answerBody | ConvertTo-Json) -ContentType 'application/json' -Headers $headers
        $debugCalls.Add([PSCustomObject]@{ Step = 'Answer'; Url = $answerUrl; Body = $answerBody; Outcome = 'Success'; Detail = $answerResult.Summary })
    }# try the final answer call
    catch
    {
        $debugCalls.Add([PSCustomObject]@{ Step = 'Answer'; Url = $answerUrl; Body = $answerBody; Outcome = 'Error'; Detail = $_.Exception.Message })
        $script:DPXCEFederationHandoffDebug = [PSCustomObject]@{ Calls = $debugCalls }
        throw ("Federation handoff failed at Step 7 (Answer): " + $_.Exception.Message)
    }# catch the final answer call

    if (-not $answerResult.Success)
    {
        $debugCalls.Add([PSCustomObject]@{ Step = 'Answer'; Url = $answerUrl; Body = $answerBody; Outcome = 'Failure'; Detail = $answerResult.Message })
        $script:DPXCEFederationHandoffDebug = [PSCustomObject]@{ Calls = $debugCalls }
        throw ("Federation handoff failed at Step 7 (Answer): " + $answerResult.Message)
    }# if the final answer reported failure

    Write-Verbose "Federation handoff complete. Login succeeded."
    $debugFragment = [PSCustomObject]@{ Calls = $debugCalls }
    $result = $answerResult.Result
    $result | Add-Member -NotePropertyName 'Debug' -NotePropertyValue $debugFragment -Force
    return $result
}# function Invoke-DpxFederationHandoff
###########
