<#
.SYNOPSIS
    Represents a Delinea Platform Policy Services Rule Library entry.
.DESCRIPTION
    DpxRuleLibrary maps the rule library entries returned by the policy-services api/RuleLibrary endpoint.
    A rule library entry is a Rego rule (Content) with the json schema (JsonSchema) that defines the data
    a policy of that rule category may supply to the OPA engine. The endpoint returns the fields id,
    externalId, content, jsonSchema, name, description, labels, policyLibraryIds, deleted, level,
    isExclusive, and category; this class surfaces all of them, mirroring the OpenAPI contract. The class
    also carries DisplayName, a title-cased English name derived from the raw plc.* localization key; rule
    names that are not localization keys pass through unchanged.
.NOTES
    Author: Daniel Rivera
    Version: 1.3.2
    Official Documentation: https://docs.delinea.com/online-help/platform-api/start.htm
    This file is loaded three ways: as part of the traditional module (DPXCE.psm1 dot-sources Classes/ off $PSScriptRoot), from the Cloud Grab loader (DPXCE.ps1, which downloads and dot-sources every repo *.ps1), and from the Local Loader (DPXCE_local.ps1, which dot-sources every *.ps1 off $PSScriptRoot). It uses no $PSScriptRoot of its own, so it stays safe under all three.
    Class: DpxRuleLibrary
    Associated cmdlet: Get-DpxRulesLibrary
#>

[NoRunspaceAffinity()]
class DpxRuleLibrary
{
    # identity
    [System.String]$Id
    [System.String]$ExternalId
    [System.String]$Name
    [System.String]$DisplayName  # friendly name derived from the plc.* localization key (raw Name is kept)
    [System.String]$Description

    # category and level
    [System.String]$Category      # RuleCategory: Mfa, General, Audit, Other, AccessMode, AccessActions
    [System.String]$Level         # Owner: User, Platform

    # body of the rule
    [System.String]$Content       # Rego content of the library (nullable)
    [System.String]$JsonSchema    # Json schema of data required for the rego

    # availability
    [System.Boolean]$IsExclusive
    [System.String[]]$Labels
    [System.Object[]]$PolicyLibraryIds   # rego object available for specific policy types

    # lifecycle
    [Nullable[System.DateTime]]$Deleted

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxRuleLibrary() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxRuleLibrary($data)
    {
        $this.Init()
        if ($null -ne $data)
        {
            Set-DpxEntityData $this $data
        }# if the source object exists (guards a null / error return)

        # derive the friendly display name from the raw plc.* localization key (null-safe)
        $this.DisplayName = ConvertTo-DpxDisplayName -Name $this.Name
    }# DpxRuleLibrary($data)

    # Init applies the custom type name that drives formatting (format.ps1xml).
    # [PSTypeName] is not resolvable as an attribute in PowerShell 7.6, so the type
    # name is inserted into PSObject.TypeNames from every constructor instead.
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.PolicyServices.RuleLibrary')
    }# Init()
}# class DpxRuleLibrary
