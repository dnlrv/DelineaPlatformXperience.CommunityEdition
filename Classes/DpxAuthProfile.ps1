<#
.SYNOPSIS
    Represents a Delinea Platform Identity Authentication Profile.
.DESCRIPTION
    DpxAuthProfile maps the authentication profile objects returned by the identity API api/AuthProfile
    endpoints. An authentication profile defines the login challenge set a user must pass to sign in to
    Platform services - a set of selected authentication mechanisms (Challenges) valid for a window
    (DurationInMinutes). Profiles are returned by GetProfileList (all profiles) and GetProfile (by uuid).
    The documented response fields are Uuid, Name, Description, DurationInMinutes, Challenges, and
    AdditionalData; this class surfaces all of them, mirroring the OpenAPI contract.
.NOTES
    Author: Daniel Rivera
    Version: 1.3.1
    Official Documentation: https://docs.delinea.com/online-help/platform-api/start.htm
    This file is loaded three ways: as part of the traditional module (DPXCE.psm1 dot-sources Classes/ off $PSScriptRoot), from the Cloud Grab loader (DPXCE.ps1, which downloads and dot-sources every repo *.ps1), and from the Local Loader (DPXCE_local.ps1, which dot-sources every *.ps1 off $PSScriptRoot). It uses no $PSScriptRoot of its own, so it stays safe under all three.
    Class: DpxAuthProfile
    Associated cmdlet: Get-DpxAuthProfile
#>

[NoRunspaceAffinity()]
class DpxAuthProfile
{
    # identity
    [System.String]$Uuid
    [System.String]$Name
    [System.String]$Description

    # how many minutes the profile is valid
    [System.Int32]$DurationInMinutes

    # selected authentication mechanisms
    [System.String[]]$Challenges

    # DataEntity with additional data (default null)
    [System.Collections.Hashtable]$AdditionalData

    # empty constructor for the data-durable / object-ephemeral rehydration path
    DpxAuthProfile() { $this.Init() }

    # light constructor: map fields only, no API calls
    DpxAuthProfile($data)
    {
        $this.Init()
        if ($null -ne $data)
        {
            Set-DpxEntityData $this $data
        }# if the source object exists (guards a null / error return)
    }# DpxAuthProfile($data)

    # Init applies the custom type name that drives formatting (format.ps1xml).
    # [PSTypeName] is not resolvable as an attribute in PowerShell 7.6, so the type
    # name is inserted into PSObject.TypeNames from every constructor instead.
    hidden [void] Init()
    {
        $this.PSObject.TypeNames.Insert(0, 'Delinea.Platform.Identity.AuthProfile')
    }# Init()
}# class DpxAuthProfile
