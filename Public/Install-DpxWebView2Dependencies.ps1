###########
#region ### global:Install-DpxWebView2Dependencies # CMDLETDESCRIPTION : Install the WebView2 SDK assemblies the federated login popup needs, from the official Microsoft NuGet package :
###########

function Install-DpxWebView2Dependencies
{
    <#
    .SYNOPSIS
    Install the WebView2 SDK assemblies the federated login popup needs, from the official Microsoft NuGet package.

    .DESCRIPTION
    The federated (SAML/OIDC) login path loads three WebView2 SDK assemblies (Microsoft.Web.WebView2.Core.dll,
    Microsoft.Web.WebView2.WinForms.dll, and WebView2Loader.dll). These are NOT part of the preinstalled Edge
    WebView2 Runtime; they ship in the Microsoft.Web.WebView2 NuGet package. This helper downloads that package
    from api.nuget.org, verifies every assembly is Authenticode-signed by Microsoft, and installs them to a
    per-user folder the module searches. Nothing is written unless every signature verifies.

    If you prefer not to use this cmdlet, you can download the same assemblies yourself from the
    Microsoft.Web.WebView2 NuGet package and place them in the target folder manually - see the
    module README for the steps.

    This is the compliance-friendly alternative to shipping the binaries in the module: the user (or their IT)
    pulls them from Microsoft's own feed, signature-checked, instead of from a public repo. It installs per-user
    under %LOCALAPPDATA%\Dpxce\Dependencies by default, so no elevation is required.

    .PARAMETER Version
    The Microsoft.Web.WebView2 package version to install. Defaults to the module's pinned version.

    .PARAMETER Path
    The folder to install the three assemblies into. Defaults to $env:DPXCE_DependenciesPath if set, otherwise
    the per-user folder %LOCALAPPDATA%\Dpxce\Dependencies.

    .PARAMETER Force
    Overwrite any existing assemblies at the target.

    .EXAMPLE
    Install-DpxWebView2Dependencies

    Installs the three WebView2 SDK assemblies to the default per-user folder.

    .NOTES
    Requires outbound HTTPS to api.nuget.org. Air-gapped environments should stage the assemblies by other means
    and set $env:DPXCE_DependenciesPath to point the module at them.

    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-11-30
    - Version: 1.1

    .LINK
    [Original author: Daniel Rivera](https://github.com/dnlrv)
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param
    (
        # the Microsoft.Web.WebView2 package version to install; pin this to the latest stable release
        [System.String]$Version = '1.0.2365.46',

        # folder to install the assemblies into; defaults to the env override or the per-user LOCALAPPDATA folder
        [System.String]$Path,

        # overwrite any existing assemblies at the target
        [Switch]$Force
    )

    # enforce TLS 1.2 for the download, same as the REST layer
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    # resolve the per-user target folder
    if (-not $Path)
    {
        if ($env:DPXCE_DependenciesPath)
        {
            $Path = $env:DPXCE_DependenciesPath
        }# if an explicit dependencies path was set
        else
        {
            $defaultRoot = Join-Path -Path $env:LOCALAPPDATA -ChildPath 'Dpxce'
            $Path = Join-Path -Path $defaultRoot -ChildPath 'Dependencies'
        }# else default to the per-user LOCALAPPDATA folder
    }# if no explicit path was given

    # The managed assemblies ship under the .NET Core target (netcoreapp3.0), which loads on
    # PowerShell 7 (net6.0+). The native WebView2Loader.dll is per-architecture, so select the
    # runtimes/win-{arch} RID that matches this process.
    $arch = [System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture
    switch ($arch.ToString())
    {
        'X64'   { $loaderRid = 'win-x64' }
        'X86'   { $loaderRid = 'win-x86' }
        'Arm64' { $loaderRid = 'win-arm64' }
        default { throw "Unsupported processor architecture: $arch. This cmdlet requires x64, x86, or Arm64." }
    }# end architecture switch

    $members = @(
        @{ Relative = 'lib/netcoreapp3.0/Microsoft.Web.WebView2.Core.dll';     Name = 'Microsoft.Web.WebView2.Core.dll' }
        @{ Relative = 'lib/netcoreapp3.0/Microsoft.Web.WebView2.WinForms.dll'; Name = 'Microsoft.Web.WebView2.WinForms.dll' }
        @{ Relative = "runtimes/$loaderRid/native/WebView2Loader.dll";         Name = 'WebView2Loader.dll' }
    )

    # confirm before spending time and bandwidth on the download. Under -WhatIf ShouldProcess
    # returns false here, so the cmdlet exits before creating staging or touching the network,
    # which keeps the preview free of side effects (New-Item -WhatIf does not create the folder).
    if (-not $PSCmdlet.ShouldProcess($Path, ("Install WebView2 SDK assemblies (version {0})" -f $Version)))
    {
        return
    }# if the user declined the ShouldProcess prompt / running under -WhatIf

    Write-Verbose ("Downloading Microsoft.Web.WebView2 {0} from api.nuget.org." -f $Version)
    $packageUrl = "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/{0}/microsoft.web.webview2.{0}.nupkg" -f $Version

    $staging = Join-Path -Path $env:TEMP -ChildPath ('dpxce-wv2-{0}' -f ([System.Guid]::NewGuid().ToString('N')))
    New-Item -ItemType Directory -Force -Path $staging | Out-Null
    $packageFile = Join-Path -Path $staging -ChildPath 'microsoft.web.webview2.nupkg'
    $extracted = Join-Path -Path $staging -ChildPath 'package'

    try
    {
        Invoke-WebRequest -Uri $packageUrl -OutFile $packageFile -UseBasicParsing

        # a nupkg is a zip; expand it and verify each assembly BEFORE anything is written to the target
        Expand-Archive -Path $packageFile -DestinationPath $extracted -Force

        foreach ($member in $members)
        {
            $source = Join-Path -Path $extracted -ChildPath $member.Relative
            if (-not (Test-Path -LiteralPath $source))
            {
                throw ("Expected assembly {0} not found in the package. The package layout may have changed for version {1}." -f $member.Relative, $Version)
            }# if the assembly is missing from the package

            $sig = Get-AuthenticodeSignature -LiteralPath $source
            if ($sig.Status -ne 'Valid')
            {
                throw ("Assembly {0} is not validly signed ({1}). Refusing to install." -f $member.Name, $sig.Status)
            }# if the signature did not verify

            if ($sig.SignerCertificate.Subject -notmatch 'CN=Microsoft')
            {
                throw ("Assembly {0} is signed by [{1}], not Microsoft. Refusing to install." -f $member.Name, $sig.SignerCertificate.Subject)
            }# if the signer was not Microsoft
        }# foreach member

        New-Item -ItemType Directory -Force -Path $Path | Out-Null
        foreach ($member in $members)
        {
            $source = Join-Path -Path $extracted -ChildPath $member.Relative
            $target = Join-Path -Path $Path -ChildPath $member.Name
            if ((Test-Path -LiteralPath $target) -and -not $Force)
            {
                throw ("{0} already exists at the target. Use -Force to overwrite." -f $member.Name)
            }# if an existing file would be silently overwritten
            Copy-Item -LiteralPath $source -Destination $target -Force
            Write-Verbose ("Installed {0}." -f $member.Name)
        }# foreach member

        Write-Verbose ("WebView2 SDK assemblies installed to [{0}]." -f $Path)
        [PSCustomObject]@{
            Path       = $Path
            Version    = $Version
            Assemblies = $members.Name
        }
    }
    finally
    {
        Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
    }# try / finally to clean up the staging folder
}# function Install-DpxWebView2Dependencies
#endregion
###########
