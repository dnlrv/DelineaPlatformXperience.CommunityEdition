###########
#region ### ConvertTo-DpxHashtable # Convert a PSCustomObject (or hashtable) into a hashtable :
###########
function ConvertTo-DpxHashtable
{
    <#
    .SYNOPSIS
    Recursively convert a PSCustomObject (or hashtable) into a hashtable.

    .DESCRIPTION
    Returns an empty hashtable for a null input so callers always get a safe, accessible map.
    Handles the nested settings/secrets shape (a map of maps).

    .PARAMETER InputObject
    The PSCustomObject or hashtable to convert. A null value returns an empty hashtable.

    .OUTPUTS
    System.Collections.Hashtable

    .NOTES
    Cmdlet info:
    - Author: Daniel Rivera
    - Date: 2026-12-15
    - Version: 1.2.0

    .COMPONENT
    DelineaPlatformXperience
    #>
    [CmdletBinding()]
    param
    (
        [Parameter(Mandatory = $true)]
        [System.Object]$InputObject
    )

    if ($null -eq $InputObject)
    {
        return @{}
    }
    if ($InputObject -is [System.Collections.Hashtable])
    {
        return $InputObject
    }

    $out = @{}
    foreach ($prop in $InputObject.PSObject.Properties)
    {
        if ($prop.Value -is [System.Management.Automation.PSCustomObject])
        {
            $out[$prop.Name] = ConvertTo-DpxHashtable $prop.Value
        }# if nested, recurse
        else
        {
            $out[$prop.Name] = $prop.Value
        }# else scalar, keep as-is
    }# foreach property

    return $out
}# function ConvertTo-DpxHashtable
###########
#endregion
###########
