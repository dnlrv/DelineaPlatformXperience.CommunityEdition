<#
.SYNOPSIS
    Represents a Delinea Platform Policy Services Policy Library entry.
.DESCRIPTION
    DpxPolicyLibrary maps the policy library entries returned by the policy-services api/PolicyLibrary
    endpoints. A policy library entry defines a policy type the Platform can create - its action id, name,
    labels, whether it auto-assigns and deploys to endpoints, and the per-section configuration
    (action / subject / target / condition / rule) that governs what a policy of this type may contain.
    The list endpoint returns the fields id, actionId, name, description, labels, sectionConfiguration,
    deleted, level, isAutoAssigned, entitlements, and deployableToEndpoints; the by-id endpoint returns a
    subset (id, actionId, name, description, labels, sectionConfiguration, deployableToEndpoints). This
    class surfaces all of them, mirroring the OpenAPI contract. The class also carries DisplayName, a
    title-cased English name derived from the raw plc.* localization key (matching the product UI's
    default-locale name); the raw Name key is kept for scripting and future localization work.
.NOTES
    Author: Daniel Rivera
    Version: 1.3.2
    Official Documentation: https://docs.delinea.com/online-help/platform-api/start.htm
    This file is loaded three ways: as part of the traditional module (DPXCE.psm1 dot-sources Classes/ off $PSScriptRoot), from the Cloud Grab loader (DPXCE.ps1, which downloads and dot-sources every repo *.ps1), and from the Local Loader (DPXCE_local.ps1, which dot-sources every *.ps1 off $PSScriptRoot). It uses no $PSScriptRoot of its own, so it stays safe under all three.
    Class: DpxPolicyLibrary
    Associated cmdlet: Get-DpxPolicyLibrary
#>

[NoRunspaceAffinity()]
class DpxPolicyLibrary
{
    # identity
    [System.String]$Id
    [System.String]$ActionId
    [System.String]$Name
    [System.String]$DisplayName  # friendly name derived from the plc.* localization key (raw Name is kept)
    [System.String]$Description

    # labels / categories of this library, e.g. SOC 2, Delinea
    [System.String[]]$Labels

    # per-section availability configuration (action / subject / target / condition / rule)
    [System.Collections.Hashtable]$SectionConfiguration

    # lifecycle and behavior
    [Nullable[System.DateTime]]$Deleted
    [System.String]$Level           # Owner: User, Platform
    [System.Boolean]$IsAutoAssigned
    [System.Object[]]$Entitlements
    [System.Boolean]$DeployableToEndpoints

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxPolicyLibrary() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxPolicyLibrary($data)
    {
        $this.Init()
        if ($null -ne $data)
        {
            Set-DpxEntityData $this $data
        }# if the source object exists (guards a null / error return)

        # derive the friendly display name from the raw plc.* localization key (null-safe)
        $this.DisplayName = ConvertTo-DpxDisplayName -Name $this.Name
    }# DpxPolicyLibrary($data)

    # Init applies the custom type name that drives formatting (format.ps1xml).
    # [PSTypeName] is not resolvable as an attribute in PowerShell 7.6, so the type
    # name is inserted into PSObject.TypeNames from every constructor instead.
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.PolicyServices.PolicyLibrary')
    }# Init()
}# class DpxPolicyLibrary
