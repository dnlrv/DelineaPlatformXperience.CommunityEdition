###########
#region ### global:New-DpxFederationDebugCapture # Builds the redacted in-memory federation debug capture :
###########
function New-DpxFederationDebugCapture
{
    <#
    .SYNOPSIS
    Assemble the redacted, in-memory federation debug capture from the challenge and handoff fragments.

    .DESCRIPTION
    Connect-DpxTenant calls this after a federated attempt (success or failure) to build a single debug
    object, then stashes it in $Global:DPXCELastFederationDebug for the on-demand Copy-DpxFederationDebug
    cmdlet. Every string in the object is passed through ConvertTo-DpxRedactedString, so the saved capture
    never holds a live credential. The page HTML is truncated to 4 KB to keep the artifact small enough to
    paste.

    .PARAMETER Challenge
    The Debug fragment returned by Invoke-DpxFederationChallenge (NavTrail, ContinueUrl, PageText,
    BrowserVersion, FieldNames, FieldCount). May be $null when the attempt failed before the
    browser produced anything.

    .PARAMETER Handoff
    The Debug fragment returned by Invoke-DpxFederationHandoff (Calls). May be $null when the attempt
    failed before the handoff ran.

    .PARAMETER Connection
    A object with Url and User describing the connect attempt.

    .OUTPUTS
    A PSCustomObject describing the redacted capture (Header, NavigationTrail, Callback, PageText, Handoff).
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param
    (
        [System.Object]$Challenge,
        [System.Object]$Handoff,
        [System.Object]$Connection
    )

    # --- environment block ---
    $os = $null
    try { $os = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription.Trim() }
    catch { $os = [string]([System.Environment]::OSVersion.Version) }# catch - fall back to the OS version object
    $module = Get-Module -Name 'DPXCE' -ErrorAction SilentlyContinue
    $moduleVersion = if ($module) { $module.Version.ToString() } else { '' }# if the module was available
    $browserVersion = if ($Challenge -and $Challenge.PSObject.Properties.Name -contains 'BrowserVersion') { [string]$Challenge.BrowserVersion } else { '' }

    $header = [ordered]@{
        Generated  = (Get-Date).ToString('s')
        Module     = "DelineaPlatformXperience.CommunityEdition $moduleVersion"
        PowerShell = $PSVersionTable.PSVersion.ToString()
        OS         = $os
        WebView2   = $browserVersion
        Connection = if ($Connection) { [string]$Connection.Url } else { '' }
        User       = if ($Connection) { [string]$Connection.User } else { '' }
    }

    # --- navigation trail (redacted) ---
    $trail = @()
    if ($Challenge -and $Challenge.PSObject.Properties.Name -contains 'NavTrail' -and $Challenge.NavTrail)
    {
        foreach ($u in @($Challenge.NavTrail))
        {
            $trail += ConvertTo-DpxRedactedString -Text ([string]$u)
        }# foreach ($u in $Challenge.NavTrail)
    }# if the challenge produced a navigation trail

    # --- harvested callback (redacted) ---
    $continueUrl = if ($Challenge -and $Challenge.PSObject.Properties.Name -contains 'ContinueUrl') { [string]$Challenge.ContinueUrl } else { '' }
    $fieldCount = if ($Challenge -and $Challenge.PSObject.Properties.Name -contains 'FieldCount') { [int]$Challenge.FieldCount } else { 0 }
    $fieldNames = if ($Challenge -and $Challenge.PSObject.Properties.Name -contains 'FieldNames') { @($Challenge.FieldNames) } else { @() }
    $callback = [ordered]@{
        Url    = (ConvertTo-DpxRedactedString -Text $continueUrl)
        Fields = ("[{0}] ({1})" -f $fieldCount, ($fieldNames -join ', '))
    }

    # --- page text (redacted, truncated to 4 KB) ---
    $pageText = ''
    if ($Challenge -and $Challenge.PSObject.Properties.Name -contains 'PageText' -and $Challenge.PageText)
    {
        $raw = [string]$Challenge.PageText
        $max = 4096
        if ($raw.Length -gt $max)
        {
            $snippet = $raw.Substring(0, $max)
            $raw = $snippet + ("`n... [truncated at {0} chars]" -f $max)
        }# if the page text exceeded the cap
        $pageText = ConvertTo-DpxRedactedString -Text $raw
    }# if the challenge produced page text

    # --- handoff calls (redacted) ---
    $calls = @()
    if ($Handoff -and $Handoff.PSObject.Properties.Name -contains 'Calls' -and $Handoff.Calls)
    {
        foreach ($c in @($Handoff.Calls))
        {
            $bodyStr = ''
            if ($c -and $c.PSObject.Properties.Name -contains 'Body' -and $c.Body)
            {
                try { $bodyStr = ($c.Body | ConvertTo-Json -Depth 4 -Compress) }
                catch { $bodyStr = [string]$c.Body }# catch - use the raw value if it would not serialize
            }# if this call carried a body
            $calls += [ordered]@{
                Step    = [string]$c.Step
                Url     = (ConvertTo-DpxRedactedString -Text ([string]$c.Url))
                Body    = (ConvertTo-DpxRedactedString -Text $bodyStr)
                Outcome = [string]$c.Outcome
                Detail  = (ConvertTo-DpxRedactedString -Text ([string]$c.Detail))
            }
        }# foreach ($c in $Handoff.Calls)
    }# if the handoff produced call records

    [PSCustomObject]@{
        PSTypeName      = 'DpxFederationDebugCapture'
        Header          = $header
        NavigationTrail = $trail
        Callback        = $callback
        PageText        = $pageText
        Handoff         = $calls
    }
}# function New-DpxFederationDebugCapture
###########
