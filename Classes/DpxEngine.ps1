<#
.SYNOPSIS
    Represents an engine (a host running the workload capabilities associated with one or more Sites) returned by the Delinea Platform engine-pool API.
.DESCRIPTION
    DpxEngine maps the EngineDto object returned by the engine-pool service. An engine is the box that runs the workloads a Site needs, which is why CollectionDrns is an array (an engine can collect for several sites) rather than a single Drn like DpxSite carries.
    The engine-pool Swagger defines the following EngineDto fields: id, machineName, name, description, state, displayState, siteId, siteName, operatingSystem, osVersion, primaryFunction, groupIds, groups, requireManualUpgrades, taints, createdOn, createdBy, modifiedOn, modifiedBy, stamp, collectionDrns, settings, and engineWorkloadSettings. This class surfaces the identity, state, site, and OS fields plus GroupIds, CollectionDrns, and Settings; the nested groups, taints, and engineWorkloadSettings objects are not modeled yet.
.NOTES
    Author: Daniel Rivera
    Version: 1.3.0
    Official Documentation: https://docs.delinea.com/online-help/platform-api/start.htm
    This file is loaded three ways: as part of the traditional module (DPXCE.psm1 dot-sources Classes/ off $PSScriptRoot), from the Cloud Grab loader (DPXCE.ps1, which downloads and dot-sources every repo *.ps1), and from the Local Loader (DPXCE_local.ps1, which dot-sources every *.ps1 off $PSScriptRoot). It uses no $PSScriptRoot of its own, so it stays safe under all three.
    Class: DpxEngine
    Associated cmdlet: Get-DpxEngine
#>

# Engine availability state. The engine-pool Swagger defines this as an unnamed integer enum with nine
# slots (0-8); the Engine Management docs name five. The mapping below (Pending, Online, Key Rotation
# Pending, Stopped, Offline = 0-4) is confirmed against the live tenant (2026-12). The undocumented
# 5-8 slots are not named by the docs; a live value outside 0-4 surfaces through the raw State integer
# on DpxEngine (kept as [int], never the enum) so it can never throw on construction.
enum EngineState
{
    Pending            = 0
    Online             = 1
    KeyRotationPending = 2
    Stopped            = 3
    Offline            = 4
}

[NoRunspaceAffinity()]
class DpxEngine
{
    [System.String]$Id
    [System.String]$MachineName
    [System.String]$Name
    [System.String]$Description
    # Raw EngineState integer. Kept as int (not the enum) so an undocumented live value in the 5-8 range never throws on construction.
    [System.Int32]$State
    [System.String]$DisplayState
    [System.String]$SiteId
    [System.String]$SiteName
    [System.String]$OperatingSystem
    [System.String]$OsVersion
    [System.String]$PrimaryFunction
    [System.String[]]$GroupIds
    [System.String[]]$CollectionDrns
    [System.Boolean]$RequireManualUpgrades
    [System.DateTime]$CreatedOn
    [System.String]$CreatedBy
    [System.DateTime]$ModifiedOn
    [System.String]$ModifiedBy
    [System.String]$Stamp
    [System.Collections.Hashtable]$Settings

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxEngine() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxEngine($data)
    {
        $this.Init()
        if ($null -ne $data)
        {
            Set-DpxEntityData $this $data
        }# if the source object exists (guards a null / error return)

        # keep the dynamic map always-accessible
        if (-not $this.Settings)
        {
            $this.Settings = @{}
        }# if the settings map is unset
    }# DpxEngine($data)

    # Init applies the custom type name that drives formatting (format.ps1xml).
    # [PSTypeName] is not resolvable as an attribute in PowerShell 7.6, so the type
    # name is inserted into PSObject.TypeNames from every constructor instead.
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.EngineManagement.DpxEngine')
    }# Init()
}
