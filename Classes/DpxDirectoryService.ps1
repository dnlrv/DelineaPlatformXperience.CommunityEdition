<#
.SYNOPSIS
    Represents a directory service (an identity source) configured on a Delinea Platform tenant.
.DESCRIPTION
    DpxDirectoryService maps the directory service objects returned by the identity API Core/GetDirectoryServices endpoint. A directory service is an identity source the Platform can raise access against - Active Directory, Centrify Cloud Directory, OIDC, SAML, and so on - and a tenant can have several. The DirectoryServiceUuid is the identifier used for the service in other identity endpoints.
    The documented response fields are Service, Name, Tenant, Everybody, Description, directoryServiceUuid, Config, DisplayName, DisplayNameShort, Status, and StatusDisplay; this class surfaces all of them. Live tenants add per-service-type fields the spec does not list (Forest on AD rows, EntraTenantId/Uuid/PrimaryDomain on Entra ID rows); those are modeled as optional properties too, and can change without notice since they are undocumented.
.NOTES
    Author: Daniel Rivera
    Version: 1.2.0
    Official Documentation: https://docs.delinea.com/online-help/platform-api/start.htm
    This file is loaded three ways: as part of the traditional module (DPXCE.psm1 dot-sources Classes/ off $PSScriptRoot), from the Cloud Grab loader (DPXCE.ps1, which downloads and dot-sources every repo *.ps1), and from the Local Loader (DPXCE_local.ps1, which dot-sources every *.ps1 off $PSScriptRoot). It uses no $PSScriptRoot of its own, so it stays safe under all three.
    Class: DpxDirectoryService
    Associated cmdlet: Get-DpxDirectoryService
#>

[NoRunspaceAffinity()]
class DpxDirectoryService
{
    # identity source metadata returned by Core/GetDirectoryServices
    [System.String]$Service              # the service name (e.g. AD, CDS, OIDC, SAML)
    [System.String]$Name                 # the data service name
    [System.String]$Tenant               # the tenant id the service belongs to
    [System.Boolean]$Everybody           # whether every user can use this service
    [System.String]$Description          # description of the data service
    [System.String]$DirectoryServiceUuid # unique identifier for the directory service
    [System.String]$Config               # the directory service configuration summary
    [System.String]$DisplayName          # the display name for the service
    [System.String]$DisplayNameShort     # localized version of the display name
    [System.String]$Status               # status of the service
    [System.String]$StatusDisplay        # localized version of the status

    # per-service-type extras seen on a live tenant but NOT in the OpenAPI spec (2026-12-15):
    # AD (AdProxy) rows add Forest; Entra ID rows add EntraTenantId, Uuid, and PrimaryDomain.
    [System.String]$Forest
    [System.String]$EntraTenantId
    [System.String]$Uuid
    [System.String]$PrimaryDomain

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxDirectoryService() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxDirectoryService($data)
    {
        $this.Init()
        if ($null -ne $data)
        {
            Set-DpxEntityData $this $data
        }# if the source object exists (guards a null / error return)
    }# DpxDirectoryService($data)

    # Init applies the custom type name that drives formatting (format.ps1xml).
    # [PSTypeName] is not resolvable as an attribute in PowerShell 7.6, so the type
    # name is inserted into PSObject.TypeNames from every constructor instead.
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.Identity.DirectoryService')
    }# Init()
}# class DpxDirectoryService
