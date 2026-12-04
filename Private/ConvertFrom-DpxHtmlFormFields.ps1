###########
#region ### global:ConvertFrom-DpxHtmlFormFields # Parses hidden <input> name/value pairs out of HTML :
###########
function ConvertFrom-DpxHtmlFormFields
{
    <#
    .SYNOPSIS
    Parse the hidden <input> name/value pairs out of an HTML page.

    .DESCRIPTION
    The federation callback page carries the SAML/OIDC response as hidden form inputs. This helper
    pulls every <input> element's name and value out of the HTML, HTML-decodes the values, and
    returns them as a hashtable. It is deliberately self-contained (only .NET types) so it can be
    handed into the STA runspace that drives the WebView2 popup and unit-tested on its own.

    .PARAMETER Html
    The HTML page to parse.

    .OUTPUTS
    A hashtable keyed by input name, with the HTML-decoded value.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Hashtable])]
    param
    (
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [System.String]$Html
    )

    $fields = @{}
    if ([System.String]::IsNullOrEmpty($Html))
    {
        return $fields
    }# if there is no HTML to parse

    $inputTags = [regex]::Matches($Html, '(?is)<input\b[^>]*>')
    foreach ($tag in $inputTags)
    {
        $nameMatch = [regex]::Match($tag.Value, 'name\s*=\s*"([^"]*)"')
        if (-not $nameMatch.Success)
        {
            continue
        }# if this input has no name attribute
        $valueMatch = [regex]::Match($tag.Value, 'value\s*=\s*"([^"]*)"')
        $value = if ($valueMatch.Success) { $valueMatch.Groups[1].Value } else { '' }# if a value attribute exists
        $fields[$nameMatch.Groups[1].Value] = [System.Net.WebUtility]::HtmlDecode($value)
    }# foreach ($tag in $inputTags)

    return $fields
}# function ConvertFrom-DpxHtmlFormFields
###########
