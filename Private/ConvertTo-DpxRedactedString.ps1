###########
#region ### global:ConvertTo-DpxRedactedString # Redacts credential material in a string for the federation debug report :
###########
function ConvertTo-DpxRedactedString
{
    <#
    .SYNOPSIS
    Strip credential material out of a string so it is safe to put in the federation debug report.

    .DESCRIPTION
    The federation debug capture is meant to be copied to the clipboard and handed to the maintainer,
    sometimes into a public issue. This helper removes the credential-bearing values while keeping the
    diagnostic values (session identifiers, URL structure, status codes, error messages). It is a pure
    function (only .NET regex) so it can be unit-tested on its own and reused everywhere a debug string
    is produced.

    Redacted:

      - ContinueToken=<v>      the reverse-engineered federation continue token (URL query)
      - SAMLResponse=<v>       the SAML assertion (URL query)
      - access_token / refresh_token / id_token   OAuth tokens (JSON object or URL/form)
      - the reattach body's Answer value, which carries the continue token under a different key
      - code=<v>               the OIDC authorization code, but only inside an authorize/callback URL

    Kept (diagnostic):

      - SessionId / MechanismId   already emitted by Connect-DpxTenant in normal -Verbose output
      - URL structure, the navigation trail, harvested field names and counts
      - step status codes, success flags, and error messages

    .PARAMETER Text
    The string to redact. Accepts pipeline input.

    .OUTPUTS
    The redacted string.
    #>
    [CmdletBinding()]
    [OutputType([System.String])]
    param
    (
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [AllowEmptyString()]
        [System.String]$Text
    )
    process
    {
        $s = $Text

        # federation continue token in a URL query (...&ContinueToken=<guid>&...)
        $s = $s -replace '(?i)continueToken=[^&\s"]+', 'ContinueToken=[REDACTED]'

        # SAML assertion carried in a URL query
        $s = $s -replace '(?i)SAMLResponse=[^&\s"]+', 'SAMLResponse=[REDACTED]'

        # OAuth tokens in a JSON object ("access_token": "***")
        $s = $s -replace '(?i)"(access[_-]?token|refresh[_-]?token|id[_-]?token)"\s*:\s*"[^"]*"', '"${1}": "[REDACTED]"'

        # defensive: the same tokens in URL/form form, when not part of a larger word (so 'validtoken' is safe)
        $s = $s -replace '(?i)(?<![A-Za-z0-9])(access[_-]?token|refresh[_-]?token|id[_-]?token)\s*[:=]\s*"?[^&\s"]+', '${1}=[REDACTED]'

        # the reverse-engineered reattach body carries the continue token under the "Answer" key
        $s = $s -replace '(?i)("Action"\s*:\s*"Reattach"\s*,\s*"Answer"\s*:\s*")[^"]*(")', '${1}[REDACTED]$2'

        # contextual: OIDC authorization code, only inside an authorize/callback URL
        if ($s -match '(?i)authorize|/connect/')
        {
            $s = $s -replace '(?i)([?&]code=)[^&\s"]+', '${1}[REDACTED]'
        }# if this looks like an authorize/callback URL

        $s
    }# process
}# function ConvertTo-DpxRedactedString
###########
