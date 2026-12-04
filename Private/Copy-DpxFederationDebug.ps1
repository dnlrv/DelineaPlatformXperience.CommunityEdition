###########
#region ### global:Copy-DpxFederationDebug # Renders the captured federation debug report and copies it to the clipboard :
###########
function Copy-DpxFederationDebug
{
    <#
    .SYNOPSIS
    Copy the last federated login debug report to the clipboard.

    .DESCRIPTION
    Connect-DpxTenant captures a redacted federation debug object on every federated attempt and stashes
    it in $Global:DPXCELastFederationDebug. This helper renders that object into a single text report and
    copies it to the clipboard, so a user on a locked-down laptop can paste it straight into a support
    issue without any file ever touching the disk.

    It is intentionally not exported. To use it, dot-source it from the module's Private folder, then run
    it after a connect:

        . "$((Get-Module DPXCE).ModuleBase)\Private\Copy-DpxFederationDebug.ps1"
        Connect-DpxTenant -Url yourtenant.delinea.app -User you@yourtenant.com   # a federated attempt first
        Copy-DpxFederationDebug                                                  # report is now on the clipboard

    The report is built from an already-redacted capture (tokens are stripped in Connect-DpxTenant before
    the capture is saved), and it is redacted a second time here as defense in depth.

    .PARAMETER PassThru
    Write the rendered report to the output stream instead of the clipboard. Useful when no clipboard is
    available (for example a remote session), so the report can be redirected to a file.

    .OUTPUTS
    When -PassThru is used, the rendered report text.
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param
    (
        # Render the report to the output stream instead of the clipboard.
        [System.Management.Automation.SwitchParameter]$PassThru
    )

    $capture = $Global:DPXCELastFederationDebug

    if (-not $capture)
    {
        throw 'No federated login attempt was captured in this session. Run Connect-DpxTenant against a federated tenant first, then run Copy-DpxFederationDebug again.'
    }# if no capture was available

    # render the capture to a text report
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('=== DPXCE Federated Login Debug ===')
    $h = $capture.Header
    $lines.Add(("Generated:    {0}" -f $h.Generated))
    $lines.Add(("Module:       {0}" -f $h.Module))
    $lines.Add(("PowerShell:   {0}" -f $h.PowerShell))
    $lines.Add(("OS:           {0}" -f $h.OS))
    $lines.Add(("WebView2:     {0}" -f $h.WebView2))
    $lines.Add(("Attempt:      {0}  as  {1}" -f $h.Connection, $h.User))
    $lines.Add('')
    $lines.Add('--- Navigation trail ---')
    if ($capture.NavigationTrail -and $capture.NavigationTrail.Count)
    {
        foreach ($t in $capture.NavigationTrail) { $lines.Add($t) }
    }# if there were navigation events
    else
    {
        $lines.Add('(none)')
    }
    $lines.Add('')
    $lines.Add('--- Harvested callback ---')
    $lines.Add(("URL:      {0}" -f $capture.Callback.Url))
    $lines.Add(("Fields:   {0}" -f $capture.Callback.Fields))
    $lines.Add('')
    $lines.Add('--- Page (truncated) ---')
    if ($capture.PageText) { $lines.Add($capture.PageText) }
    else { $lines.Add('(none)') }# if there was page text
    $lines.Add('')
    $lines.Add('--- Server handoff ---')
    if ($capture.Handoff -and $capture.Handoff.Count)
    {
        foreach ($c in $capture.Handoff)
        {
            $lines.Add(("{0}: {1} {2}" -f $c.Step, $c.Outcome, $c.Url))
            if ($c.Body) { $lines.Add(("    body    {0}" -f $c.Body)) }# if a request body was captured
            if ($c.Detail) { $lines.Add(("    detail  {0}" -f $c.Detail)) }# if a response or error was captured
        }# foreach ($c in $capture.Handoff)
    }# if the handoff produced call records
    else
    {
        $lines.Add('(the handoff did not run)')
    }

    $report = ($lines -join "`r`n")

    # defense in depth: redact once more, inside the module scope so the private helper is reachable.
    # the capture is already redacted at creation time; this catches a token a future field might slip in.
    try
    {
        $redact = { param($r) $r | ConvertTo-DpxRedactedString }
        $report = & (Get-Module DPXCE) $redact $report
    }# try a best-effort second redaction
    catch { }# catch - the capture was already redacted at creation time

    if ($PassThru)
    {
        Write-Output $report
        return
    }# if -PassThru

    try
    {
        Set-Clipboard -Value $report
    }# try to write the clipboard
    catch
    {
        Write-Warning "Could not write to the clipboard ({0}). Re-run with -PassThru to print the report, or redirect it to a file." -f $_.Exception.Message
        Write-Output $report
        return
    }# catch - fall back to the stream

    Write-Host 'Federated login debug copied to the clipboard.' -ForegroundColor Green
    Write-Host 'Paste it into your support issue or a file. Tokens have been redacted.' -ForegroundColor Green
}# function Copy-DpxFederationDebug
###########
