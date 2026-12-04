###########
#region ### global:Invoke-DpxFederationChallenge # Opens a WebView2 window for the IdP redirect and harvests the federation callback :
###########
function Invoke-DpxFederationChallenge
{
    <#
    .SYNOPSIS
    Drive the federated (SAML/OIDC) login popup and harvest the federation callback.

    .DESCRIPTION
    For a federated user, StartAuthentication returns an IdpRedirectUrl. This helper opens a small
    Edge WebView2 window, navigates the user to the IdP, lets them authenticate (MFA/FIDO2 handled
    at the IdP), and watches for the Delinea federation callback
    (https://.../identity-federation/connect/authorize). When the callback loads it harvests the
    hidden form inputs (SAMLResponse/RelayState for SAML, or code/state/iss for OIDC) and returns
    them for the continuation in Invoke-DpxFederationHandoff.

    This is the only place in the module that needs the Edge WebView2 Runtime and an interactive
    desktop. It is reached only for a federated user, so plain password/MFA connects never touch it.

    .PARAMETER IdpRedirectUrl
    The IdpRedirectUrl value returned by StartAuthentication for the federated user.

    .PARAMETER TimeoutSeconds
    How long, in seconds, to wait for the user to complete the IdP login before closing the popup.

    .OUTPUTS
    A PSCustomObject with CallBackUrl (the callback URL that was hit) and Fields (a hashtable of the
    harvested hidden form inputs).

    .NOTES
    The WebView2 driving technique here: an STA runspace, the native loader on the DLL search path,
    an explicit writable user-data folder, and the async operation surfacing as a Task.
    #>
    [CmdletBinding()]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.String]$IdpRedirectUrl,

        [Parameter(Mandatory = $false)]
        [ValidateRange(30, 1800)]
        [System.Int32]$TimeoutSeconds = 300
    )

    Write-Verbose ("Invoke-DpxFederationChallenge invoked for IdpRedirectUrl [{0}]." -f ($IdpRedirectUrl -replace '(?<=\?)\S+', '...'))

    # --- helper: locate the WebView2 assemblies (installed by Install-DpxWebView2Dependencies, or staged manually) ---
    function Get-DependenciesPath
    {
        # probe, in order: explicit override, the per-user install (%LOCALAPPDATA%\Dpxce\Dependencies, from Install-DpxWebView2Dependencies), then any folder manually staged next to the module or at the CWD
        $candidates = @()
        if ($env:DPXCE_DependenciesPath)
        {
            $candidates += $env:DPXCE_DependenciesPath
        }# if an explicit override was set
        if ($env:LOCALAPPDATA)
        {
            $localRoot = Join-Path -Path $env:LOCALAPPDATA -ChildPath 'Dpxce'
            $candidates += (Join-Path -Path $localRoot -ChildPath 'Dependencies')
        }# if the per-user install location applies
        if ($PSScriptRoot)
        {
            $candidates += (Join-Path (Split-Path -Path $PSScriptRoot -Parent) 'Dependencies')
            $candidates += (Join-Path -Path $PSScriptRoot -ChildPath 'Dependencies')
        }# if running as the Traditional module (psm1), $PSScriptRoot is the Private folder
        $candidates += (Join-Path -Path (Get-Location).Path -ChildPath 'Dependencies')

        foreach ($candidate in ($candidates | Select-Object -Unique))
        {
            if (Test-Path -Path (Join-Path -Path $candidate -ChildPath 'WebView2Loader.dll'))
            {
                return $candidate
            }# if the assemblies are present here
        }# foreach ($candidate in $candidates)
        return $null
    }# function Get-DependenciesPath

    # --- helper: is the native Edge WebView2 Runtime installed? ---
    function Test-WebView2RuntimeInstalled
    {
        $guid = '{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}'
        # check both the native (64-bit) and the WOW6432 (32-bit redirected) registry views.
        # build each path as one interpolated string: 'str' + $x, 'str2' + $x inside @() collapses to
        # a single nested element under PowerShell's +/comma precedence, which silently breaks the loop.
        $roots = @(
            "HKLM:\SOFTWARE\Microsoft\EdgeUpdate\Clients\${guid}",
            "HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\${guid}"
        )
        foreach ($root in $roots)
        {
            $props = $null
            try { $props = Get-ItemProperty -Path $root -ErrorAction Stop } catch { $props = $null }
            if ($props -and $props.PSObject.Properties.Name -contains 'pv')
            {
                return $true
            }# if a version value is present
        }# foreach ($root in ...)
        return $false
    }# function Test-WebView2RuntimeInstalled

    # hidden-input extraction is provided by the top-level ConvertFrom-DpxHtmlFormFields helper

    # --- load the WebView2 assemblies only when we actually reach federation ---
    $dependenciesPath = Get-DependenciesPath
    if (-not $dependenciesPath)
    {
        throw 'The federated login popup needs the WebView2 SDK assemblies, but none were found. Run Install-DpxWebView2Dependencies to download them from the official Microsoft NuGet package into %LOCALAPPDATA%\Dpxce\Dependencies, or set $env:DPXCE_DependenciesPath to a folder that holds Microsoft.Web.WebView2.Core.dll, Microsoft.Web.WebView2.WinForms.dll and WebView2Loader.dll.'
    }# if the Dependencies folder could not be located
    Write-Verbose ("Loaded WebView2 assemblies from [{0}]." -f $dependenciesPath)
    Add-Type -Path (Join-Path -Path $dependenciesPath -ChildPath 'Microsoft.Web.WebView2.Core.dll')
    Add-Type -Path (Join-Path -Path $dependenciesPath -ChildPath 'Microsoft.Web.WebView2.WinForms.dll')

    # the native WebView2Loader.dll is P/Invoked and is not on the default search path, so put its
    # folder first on PATH. This is required or EnsureCoreWebView2Async faults.
    if ($env:PATH -notlike ("*{0}*") -f $dependenciesPath)
    {
        $env:PATH = ("{0};{1}") -f $dependenciesPath, $env:PATH
    }# if the loader folder was not already on PATH

    # --- the WebView2 Runtime is not preinstalled on Windows Server; fail with a clear message ---
    if (-not (Test-WebView2RuntimeInstalled))
    {
        throw 'The Microsoft Edge WebView2 Runtime is not installed, which is required for federated (SAML/OIDC) login. Download it from https://developer.microsoft.com/microsoft-edge/webview2/ and install it, then run Connect-DpxTenant again. On Windows Server the runtime is not preinstalled, and the popup also requires an interactive desktop (not available on Server Core).'
    }# if the WebView2 Runtime is missing

    # --- a fresh, writable per-session user-data folder avoids E_ACCESSDENIED on environment create ---
    $userDataFolder = Join-Path -Path $env:TEMP -ChildPath ("dpxce-webview2-{0}") -f ([System.Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $userDataFolder | Out-Null
    $env:WEBVIEW2_USER_DATA_FOLDER = $userDataFolder

    $state = [ordered]@{ callBackUrl = $null; fields = @{}; err = $null; ticks = 0; log = [System.Collections.Generic.List[string]]::new(); browserVersion = $null; harvestUrl = $null; harvestDoc = $null }

    try
    {
        $runspace = [runspacefactory]::CreateRunspace()
        $runspace.ApartmentState = [System.Threading.ApartmentState]::STA
        $runspace.Open()
        $runspace.SessionStateProxy.SetVariable('idpUrl', $IdpRedirectUrl)
        $runspace.SessionStateProxy.SetVariable('timeoutSeconds', $TimeoutSeconds)
        $runspace.SessionStateProxy.SetVariable('state', $state)
        # hand the extraction function's scriptblock into the runspace so the callback harvest works there
        $runspace.SessionStateProxy.SetVariable('extractFields', $ExecutionContext.SessionState.InvokeCommand.GetCommand('ConvertFrom-DpxHtmlFormFields', 'Function').ScriptBlock)

        $powershell = [powershell]::Create()
        $powershell.Runspace = $runspace
        $powershell.AddScript(@'
            try {
                Add-Type -AssemblyName System.Windows.Forms, System.Drawing, Microsoft.Web.WebView2.WinForms
                $form = New-Object System.Windows.Forms.Form
                $form.Text = 'Delinea Platform sign-in'
                $form.Width = 820; $form.Height = 640
                $web = New-Object Microsoft.Web.WebView2.WinForms.WebView2
                $web.Dock = [System.Windows.Forms.DockStyle]::Fill
                [void]$form.Controls.Add($web)
                $script:web = $web; $script:form = $form; $script:asyncOp = $null; $script:navDone = $false; $script:navigated = $false

                $web.add_NavigationCompleted({
                    param($s, $a)
                    # record every completed navigation (final URL + web-error status) for the timeout trail
                    try { $state['log'].Add(("{0} | err={1} | code={2}" -f $script:web.CoreWebView2.Source, $a.IsWebError, $a.WebErrorStatusCode)) } catch {}
                    if ($script:navDone) { return }
                    $url = "$($script:web.CoreWebView2.Source)"
                    # harvest the FINAL post-auth URL that carries the platform session tokens
                    # (SessionId/MechanismId/ContinueToken), NOT the connect/authorize OIDC authorize
                    # request the browser passes through BEFORE the IdP login completes.
                    if ($url -match 'ContinueToken=|MechanismId=') {
                        $script:navDone = $true
                        $state['callBackUrl'] = $url
                        try { $state['browserVersion'] = [string]$script:web.CoreWebView2.BrowserVersion } catch {}
                        $state['harvestUrl'] = $url
                        $state['harvestDoc'] = $script:web.CoreWebView2.DocumentText
                        try {
                            $state['fields'] = & $extractFields $script:web.CoreWebView2.DocumentText
                        } catch { $state['err'] = "extract: $($_.Exception.Message)" }
                        $script:form.Close()
                    }
                })

                $timer = New-Object System.Windows.Forms.Timer; $timer.Interval = 200
                $timer.add_Tick({
                    $state['ticks'] = [int]$state['ticks'] + 1
                    try {
                        if ($null -eq $script:asyncOp) { $script:asyncOp = $script:web.EnsureCoreWebView2Async(); return }
                        $st = "$($script:asyncOp.Status)"
                        if ($st -eq 'RanToCompletion' -and -not $script:navigated) {
                            # start from a clean slate: drop any cookies the runtime profile carried, so a stale
                            # IdP/EntraID SSO session cannot drive the federation redirect chain into a loop.
                            # fire this and the navigation exactly once: re-firing every tick would wipe the session
                            # mid-navigation and pin the control to about:blank.
                            try { [void]$script:web.CoreWebView2.CookieManager.DeleteAllCookies() } catch {}
                            $script:navigated = $true
                            $script:web.CoreWebView2.Navigate($idpUrl)
                        } elseif ($st -eq 'Faulted') {
                            $state['err'] = "webview-init: $($script:asyncOp.Exception.InnerException.Message)"
                            $script:form.Close()
                        } elseif ($st -eq 'Canceled') {
                            $state['err'] = 'webview-init: canceled'; $script:form.Close()
                        }
                    } catch { $state['err'] = "tick: $($_.Exception.Message)"; $script:form.Close() }
                    if ([int]$state['ticks'] -gt ($timeoutSeconds * 5)) { $script:form.Close() }
                })

                $form.Add_Shown({ $timer.Start() })
                $null = $form.ShowDialog()
                $timer.Stop()
            } catch { $state['err'] = "webview: $($_.Exception.Message)" }
            return $state
'@) | Out-Null

        $null = $powershell.Invoke()
        if ($powershell.Error)
        {
            $state['err'] = "runspace: $($powershell.Error | Out-String)"
        }# if the runspace reported an error
        $powershell.Dispose()
        $runspace.Dispose()
    }
    finally
    {
        # best-effort cleanup of the per-session user-data folder (do not fail on locked handles)
        try { Remove-Item -Path $userDataFolder -Recurse -Force -ErrorAction SilentlyContinue } catch { }
    }# try / catch / finally around the STA runspace

    # build the challenge debug fragment once and stash it in module scope, so a failure (window error or
    # timeout) still leaves the browser navigation trail behind for the Copy-DpxFederationDebug helper
    $script:DPXCEFederationChallengeDebug = [PSCustomObject]@{
        NavTrail       = $state.log
        ContinueUrl    = $state.harvestUrl
        PageText       = $state.harvestDoc
        BrowserVersion = $state.browserVersion
        FieldNames     = @($state.fields.Keys)
        FieldCount     = @($state.fields.Keys).Count
    }

    # surface any failure from inside the window with an actionable message
    if ($state.err)
    {
        throw ("Federated login failed: " + $state.err)
    }# if the window reported an error

    if (-not $state.callBackUrl)
    {
        # dump the navigation trail so a hang/loop is visible instead of a bare timeout
        if ($state.log -and $state.log.Count)
        {
            Write-Verbose ("Federation navigation trail ({0} event(s)):" -f $state.log.Count)
            $state.log | ForEach-Object { Write-Verbose ("  " + $_) }
        }# if any navigation events were recorded
        throw 'Timed out or was cancelled before the federation callback was reached. No SAML/OIDC response was captured; run Connect-DpxTenant again to retry.'
    }# if no callback was captured

    Write-Verbose ("Federation callback captured. {0} field(s)." -f $state.fields.Count)

    [PSCustomObject]@{
        PSTypeName  = 'DpxFederationChallenge'
        CallBackUrl = $state.callBackUrl
        Fields      = $state.fields
        Debug       = $script:DPXCEFederationChallengeDebug
    }
}# function Invoke-DpxFederationChallenge
###########
