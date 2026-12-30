# DPXCE.psd1 manifest
@{
    RootModule = 'DPXCE.psm1'

    ModuleVersion = '1.4.0'
    GUID = 'd5b830ab-916b-4070-a028-395703da93bd' 
    Author = 'Dan Rivera'

    

    # Only public cmdlets are exported; private helpers stay module-internal
    FunctionsToExport = @(
        'Connect-DpxTenant',
        'Invoke-DpxAPI',
        'Install-DpxWebView2Dependencies',
        'Get-DpxDirectoryService',
        'Get-DpxDirectoryServiceUser',
        'Get-DpxDirectoryServiceGroup',
        'Get-DpxPolicy',
        'Get-DpxSubject',
        'Get-DpxPolicyTarget',
        'Get-DpxCollection',
        'Get-DpxEngine',
        'Get-DpxSite',
        'Get-DpxSiteSetting',
        'Get-DpxSiteSettingTemplate',
        'Get-DpxAuthProfile',
        'Get-DpxPolicyLibrary',
        'Get-DpxRulesLibrary',
        'Get-DpxCommand',
        'Get-DpxCommandGroup',
        'New-DpxAuthProfile',
        'Set-DpxAuthProfile',
        'Remove-DpxAuthProfile',
        'New-DpxSite',
        'Set-DpxSite',
        'Set-DpxSiteSetting',
        'Set-DpxSiteProxy',
        'Remove-DpxSite',
        'New-DpxEndpointLoginPolicy',
        'New-DpxLocalAdminPolicy',
        'New-DpxGranularPrivilegePolicy',
        'Search-DpxUser',
        'Search-DpxGroup'
    )

    VariablesToExport = @()

    ScriptsToProcess = @()

    CmdletsToExport = @()

    AliasesToExport = @()
}

