###########
#region ### ConvertTo-DpxDisplayName # CMDLETDESCRIPTION : Derive a friendly display name from a plc.* localization key :
###########
function ConvertTo-DpxDisplayName
{
    <#
    .SYNOPSIS
    Derive a friendly display name from a Delinea Platform localization key.

    .DESCRIPTION
    Policy Services library entities carry names that are localization keys (plc.update-collection-policy-name),
    not display strings. This helper turns those keys into the title-cased English name the product UI shows for
    the default locale (plc.update-collection-policy-name becomes Update Collection). Names that do not follow
    the plc.* convention pass through unchanged, so custom and third-party entries degrade gracefully. The raw
    key stays on the owning object; this only computes the derived view.

    .PARAMETER Name
    The raw name to derive a display name from.

    .OUTPUTS
    System.String
    The derived display name, or the input unchanged when it is not a plc.* localization key.

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-23
    - Version: 1.3.2
    - Permissions: None (pure string transform).
    #>
    [CmdletBinding()]
    param
    (
        # Raw entity name to derive a display name from.
        [Parameter(Mandatory = $false)]
        [System.String]$Name
    )

    # plain or empty names pass through untouched
    if ([string]::IsNullOrWhiteSpace($Name))
    {
        return $Name
    }# if nothing to translate
    if (-not $Name.StartsWith('plc.'))
    {
        return $Name
    }# if not a localization key

    # strip the plc. prefix and the known trailing suffixes from the key
    $key = $Name.Substring(4)
    $key = $key -replace '-policy-name$', ''
    $key = $key -replace '-policy-description$', ''
    $key = $key -replace '-rule$', ''

    # title-case each dash- or underscore-separated segment, keeping common acronyms uppercase
    $acronyms = @('mfa', 'pra', 'otp', 'sso', 'ssh', 'ad', 'id', 'sql', 'fido', 'fds')
    $words = New-Object System.Collections.Generic.List[string]
    foreach ($segment in ($key -split '[-_]'))
    {
        if (-not $segment)
        {
            continue
        }# if empty segment
        if ($acronyms -contains $segment.ToLower())
        {
            $words.Add($segment.ToUpper())
            continue
        }# if acronym
        $words.Add(($segment.Substring(0, 1).ToUpper() + $segment.Substring(1)))
    }# foreach segment

    return ($words -join ' ')
}# function ConvertTo-DpxDisplayName
###########
#endregion
###########
