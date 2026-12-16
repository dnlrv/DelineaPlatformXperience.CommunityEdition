###########
#region ### Set-DpxEntityData # Whitelist-copy an API data object onto a class instance :
###########
function Set-DpxEntityData
{
    <#
    .SYNOPSIS
    Whitelist-copy an API data object onto a class instance.

    .DESCRIPTION
    Copies each source property onto the target ONLY when the target class declares it,
    because strict PowerShell classes reject assignment to an undeclared property. Matching
    is case-insensitive, so API camelCase fields map onto PascalCase properties. A source
    PSCustomObject value is converted to a hashtable before it reaches a hashtable-typed field.

    .PARAMETER Target
    The class instance to copy fields onto.

    .PARAMETER Source
    The API data object (PSCustomObject) to copy fields from.

    .OUTPUTS
    None. Modifies the Target in place.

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
        [System.Object]$Target,

        [Parameter(Mandatory = $true)]
        [System.Object]$Source
    )

    foreach ($prop in $Source.PSObject.Properties)
    {
        # only copy fields the class actually declares
        if ($Target.PSObject.Properties.Name -contains $prop.Name)
        {
            $value = $prop.Value

            # convert nested objects to hashtables (settings/secrets maps)
            if ($value -is [System.Management.Automation.PSCustomObject])
            {
                $value = ConvertTo-DpxHashtable $value
            }# if the source value is a nested object

            $Target.($prop.Name) = $value
        }# if the target declares this property
    }# foreach source property
}# function Set-DpxEntityData
###########
#endregion
###########
