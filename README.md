# DelineaPlatformXperience.CommunityEdition (DPXCE) (unofficial Delinea Platform PowerShell Module)

A variety of functions to make working with Delinea's Platform even easier.

There are three ways to install/use DPXCE (choose one): 
- the "Cloud Grab" method 
- the "Local Loader" method
- the traditional PowerShell module method.

**This module requires PowerShell version 7.6+ or greater.**

## DelineaPlatformXperience.CommunityEdition (DPXCE) (Cloud Grab)

The Cloud Grab method invokes all the scripts directly from this GitHub repo. The biggest benefit is that any updates/fixes/enhancements to DPXCE will reflect on the next Cloud Grab, no local install is needed. The module lives completely in session memory and will disappear after closing the PowerShell session.

To get started, copy the snippet below and paste it directly into a PowerShell (Run-As Administrator not needed) window and run it. This effectively invokes every script from this GitHub repo directly as a web request and dot sources it into your current PowerShell session.

```PowerShell
$DPXCE = ([ScriptBlock]::Create(((Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/dnlrv/DelineaPlatformXperience.CommunityEdition/main/DPXCE.ps1').Content))); . $DPXCE
```

## DelineaPlatformXperience.CommunityEdition (DPXCE) (Local Loader)

The Local Loader method involves downloading the contents of the repo to any folder and using the module from there. The benefit here is that this method will work from any folder, not just the official PowerShell module folders. This is a local, but portable install of this module.

To get started, download the repo and move it into a desired folder. Then open a PowerShell session and navigate to that folder. Then run the following:

```PowerShell
. (([ScriptBlock]::Create((Get-Content .\DPXCE_local.ps1 -Raw))))
```

# DelineaPlatformXperience.CommunityEdition (DPXCE) (Traditional Module)

The Traditional Module method is downloading the module and installing it into a Microsoft approved location for PowerShell modules just like any other PowerShell module.

For example, to make this module available system-wide, place the contents of this repo in a folder located at `C:\Program Files\PowerShell\7\Modules\DPXCE`.

The module should be available with the `Import-Module DPXCE` command from that point forward.

## Disclaimer

The contents (scripts, documentation, examples) included in this repository are not supported under any Delinea standard support program, agreement, or service. The code is provided AS IS without warranty of any kind. Delinea further disclaims all implied warranties, including, without limitation, any implied warranties of merchantability or fitness for a particular purpose. The entire risk arising out of the code and content's use or performance remains with you. In no event shall Delinea, its authors, or anyone else involved in the creation, production, or delivery of the content be liable for any damages whatsoever (including, without limitation, damages for loss of business profits, business interruption, loss of business information, or other pecuniary loss) arising out of the use of or inability to use the code or content, even if Delinea has been advised of the possibility of such damages.

## Requirements

This module requires PowerShell version 7.6 at minimum. Also outbound internet access is needed since you're trying to communicate with the Platform. Proxy support is something planned in the future. The Microsoft Edge WebView2 Runtime is required only for interactive logins to a federated (SAML/OIDC) tenant. The three WebView2 SDK assemblies the module loads for that path are separate from the Runtime and are installed per-user with `Install-DpxWebView2Dependencies` (see "Federated login dependencies" below).

## How to use

Once ready by one of the three methods mentioned above, all public functions have standard PowerShell help files associated with them. So you can use `Get-Help Connect-DpxTenant` to get the help file for that cmdlet.

First you need to connect to your tenant with `Connect-DpxTenant`. There are two supported authentication methods.

### Interactive (username and password, with MFA if enabled)

```PowerShell
Connect-DpxTenant -Url myurl.delinea.app -User mycloudadmin@domain.com
```

*Federated Users (SAML/OIDC)* - When the tenant is federated, `Connect-DpxTenant` opens a small browser window that redirects you to your identity provider. Complete the sign-in there (any MFA handled by your identity provider needs no further input); the window closes automatically once authentication succeeds. This drives the popup with the Microsoft Edge WebView2 Runtime and needs an interactive desktop, so it is not available on Windows Server Core. On a bare Windows Server, install the [WebView2 Runtime](https://developer.microsoft.com/microsoft-edge/webview2/) first if you plan to connect a federated user interactively.

*Non-Federated Users* - You will be prompted for a password and whatever MFA challenge is associated with that login.

### Federated login dependencies (WebView2 SDK)

The federated popup runs on the Edge WebView2 Runtime, but the module also needs three WebView2 **SDK** assemblies (`Microsoft.Web.WebView2.Core.dll`, `Microsoft.Web.WebView2.WinForms.dll`, and `WebView2Loader.dll`). Those are separate from the Runtime and come from the `Microsoft.Web.WebView2` NuGet package. The module does not bundle them, because no security/compliance team is going to trust some random dlls from a random public repo. But I made `Install-DpxWebView2Dependencies` just for that purpose. Install them once per user; the helper pulls them straight from Microsoft's NuGet feed and verifies each one is Authenticode-signed by Microsoft before writing anything:

```PowerShell
Install-DpxWebView2Dependencies
```

This installs them per-user to `%LOCALAPPDATA%\Dpxce\Dependencies` (no elevation needed). `Connect-DpxTenant` then finds them automatically on the next federated login. To install to a different folder, pass `-Path`, or set `$env:DPXCE_DependenciesPath` to point the module at a folder that already holds the three assemblies (handy for air-gapped staging).

Prefer to do this by hand, or don't want to run the installer? You can download the same assemblies yourself and place them in the same folder. The source is the `Microsoft.Web.WebView2` NuGet package (version 1.0.2365.46) from Microsoft's feed; a `.nupkg` is just a zip archive:

```PowerShell
$version = '1.0.2365.46'
$target  = Join-Path $env:LOCALAPPDATA 'Dpxce\Dependencies'
New-Item -ItemType Directory -Force -Path $target | Out-Null

# The .nupkg is a zip; expand it anywhere and copy the assemblies out.
$pkg = Join-Path $env:TEMP "webview2.$version.nupkg"
Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/$version/microsoft.web.webview2.$version.nupkg" -OutFile $pkg
Expand-Archive $pkg (Join-Path $env:TEMP "webview2-$version") -Force

# The two managed assemblies the module loads (arch-neutral).
$lib = "$env:TEMP\webview2-$version\lib\netcoreapp3.0"
Copy-Item "$lib\Microsoft.Web.WebView2.Core.dll", "$lib\Microsoft.Web.WebView2.WinForms.dll" $target

# WebView2Loader.dll is arch-specific - match your PowerShell process.
$arch = [System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString().ToLower()
Copy-Item "$env:TEMP\webview2-$version\runtimes\win-$arch\native\WebView2Loader.dll" $target
```

Since these binaries didn't come through the installer, verify the signatures yourself before relying on them - every `Status` should be `Valid` and every `Signer` should read `CN=Microsoft Corporation`:

```PowerShell
Get-AuthenticodeSignature "$target\*.dll" |
  Select-Object @{n='File';e={$_.Path | Split-Path -Leaf}}, Status, @{n='Signer';e={$_.SignerCertificate.Subject}}
```

Once the three assemblies are in `%LOCALAPPDATA%\Dpxce\Dependencies`, `Connect-DpxTenant` finds them automatically - no other configuration needed.

### Troubleshooting a federated login

A federated login that fails or hangs - a different IdP, a Delinea platform change, or a locked-down work laptop you cannot modify - is hard to diagnose from the outside. `Connect-DpxTenant` captures a redacted debug report of every federated attempt automatically (no flag needed), covering the browser navigation trail, the harvested callback, the page (truncated), and the server handoff calls. Every token is stripped before the report is saved, so it is safe to share.

After a failed attempt, dot-source the helper and copy the report to your clipboard:

```PowerShell
. "$((Get-Module DPXCE).ModuleBase)\Private\Copy-DpxFederationDebug.ps1"
Copy-DpxFederationDebug
```

Paste what lands on the clipboard straight into a file, or into a GitHub issue, to help reproduce the problem. If there is no clipboard available (for example a remote session), add `-PassThru` to print the report instead. I do sanitize what I can with that helper function, but before sending it to anyone, also make sure that it contains nothing that you don't want disclosed anywhere else.

### Non-interactive (service account / bearer token)

Use the OAuth2 client-credentials flow with a service account registered as a confidential client:

```PowerShell
Connect-DpxTenant -Url myurl.delinea.app -Client serviceacct@myurl.delinea.app -Secret "SECRETKEYHERE"

# another way - pull it from your own secret store and pipe it in (illustrative command, not a module cmdlet)
Connect-DpxTenant -Url myurl.delinea.app -Client serviceacct@myurl.delinea.app -Secret (Get-SecretFromVault -Target MyTenantLogin)

# yet another way, password as a secure string object
Connect-DpxTenant -Url myurl.delinea.app -Client serviceacct@myurl.delinea.app -Secret $securestringpassword
```

The -Secret parameter is designed to take a plaintext `[System.String]`, like something that can be piped in or it can take a `[System.Security.SecureString]` object too.

### Underscore (_) scripts

Any `.ps1` that starts with an underscore (_) will be ignored by the module processing. This would be useful in the event you need to temporarily disable a script without removing it.

## Once Connected

If you get output from the `Connect-DpxTenant` cmdlet, you're connected and will remain connected for however long your tenant allows you to stay connected. All further cmdlets using this module from this point forward will use your credentials as if you were logged into the GUI tenant.

Use `Get-DPXCECommands` (not yet implemented) to display all cmdlets related to this module.

Some cmdlets have additional methods with the custom class objects they return. See the help file for each cmdlet for more details.

## How to update

Updating depends on what method you used:

- Cloud Grab - just run the same Cloud Grab snippet again.
- Local Loader/Traditional Module - Repeat the initial steps.

## Changelog

### 1.1.0

- **Added** interactive federated (SAML/OIDC) login. `Connect-DpxTenant` now connects federated users: when the tenant is federated it opens a small browser window that redirects you to your identity provider, and the window closes automatically once the sign-in (including any MFA handled by the IdP) succeeds. Works for both SAML and OIDC IdP bindings.
- **Added** `Install-DpxWebView2Dependencies`, which downloads the three WebView2 SDK assemblies from Microsoft's NuGet feed, verifies each is Authenticode-signed by Microsoft before writing it, and installs them per-user (no elevation). Required for the federated-login popup.
- **Added** `[System.Security.SecureString]` support on the OAuth2 `-Secret` parameter, in addition to a plaintext string.
- **Added** a redacted federated-login debug capture, built automatically on every federated attempt and copied to the clipboard with `Copy-DpxFederationDebug` for troubleshooting.
- **Changed** `Verify-DPXCEConnection` (called by `Invoke-DpxAPI` before each request) to tell a genuine transport failure (DNS, timeout) apart from an expired session, and report the real cause.
- **Changed** the `Invoke-DpxAPI` error object to record the request body size instead of the body itself, so a secret in the body is not echoed into the error; the error is still returned and `-ErrorAction Stop` is respected.
- **Changed** the interactive mechanism picker to reject an out-of-range or non-numeric selection with one clear message.

### 1.0.0

- Initial release.

## AI Disclosure

This module's creation was assisted with a local AI model (ornith-ai/Ornith-1.5-122B-GGUF Q8_0) and Hermes Agent running on my in-house business systems. Code was manually reviewed and tested by me.