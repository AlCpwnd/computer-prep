#Requires -RunAsAdministrator

param(
    [CmdletBinding]
    [Switch]$Auto,
    [Parameter()][String]$LogFile
)

function Add-LogMessage{
	param(
		[Parameter(Position=0)][String]$LogFilePath = $Script:LogFile,
		[Parameter(Mandatory, ValueFromPipeline)][String]$Message
	)
    begin{
        if(-not $LogFilePath){
            if($PSCommandPath){
                $LogFilePath = $PSScriptRoot.Replace('.ps1','.log')
                $Script:LogFile = $LogFilePath
            }else{
                $LogFilePath = "{0}\WindowsUpdate.log" -f (Get-Location).Path
                $Scrip:LogFile = $LogFilePath
            }
        }
        if(-not (Test-Path -Path $LogFilePath)){
            New-Item -Path $LogFilePath -ItemType File -Force | Out-Null
            Write-Verbose "Log file not found. Generated at: $LogFilePath"
            "{0}`tFile generated: {1}" -f (Get-Date -Format "[dd-mm-yyyy HH:MM:ss]"), $LogFilePath | Out-File -FilePath $LogFilePath -Encoding utf8 -Append
        }
    }
    process{
        $Date = Get-Date -Format '[dd-mm-yyyy HH:MM:ss]'
        "{0}`t{1}" -f $Date, $Message | Out-File -FilePath $LogFile -Append -Encoding utf8
        Write-Verbose $Message
    }

	<#
        .SYNOPSIS
        Add Message to LogFile.

        .DESCRIPTION
        Will create a log file if no corresponding file is detected.
        It will then add the message given directly or through pipe to the file with a timestamp.
    #>
}

"[WindowsUpdate Start]" | Add-LogMessage $LogFile

function Set-Environment {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        if(!(Get-PackageProvider -Name NuGet -ListAvailable -ErrorAction SilentlyContinue)){
            Install-PackageProvider -Name NuGet -Force -ErrorAction Stop
        }
        if(!(Get-Module -Name PSWindowsUpdate -ListAvailable -ErrorAction SilentlyContinue)){
            Install-Module -Name PSWindowsUpdate -Force -ErrorAction Stop
        }
        if((Get-ExecutionPolicy) -eq 'Restricted'){
            Set-ExecutionPolicy RemoteSigned -Force -ErrorAction Stop
        }
    }
    catch {
        Return $false
    }
    return $true
    <#
        .SYNOPSIS
        Prepares environment for the scripts.

        .DESCRIPTION
        Verifies the requires ExecutionPolicy, PackageProvider and Module are installed.

        .INPUTS
        None. You can't pipe objects to Set-Environment.

        .OUTPUTS
        A boolean, depending if the invironment could be modified and/or meets the requirements.

        .LINK
        Get-PackageProvider

        .LINK
        Install-PackageProvider

        .LINK
        Get-Module

        .LINK
        Install-Module

        .LINK
        Get-ExecutionPolicy

        .LINK
        Set-ExecutionPolicy
    #>
}

function Update-Computer {
    param(
        [Switch]$AutoReboot
    )
    if(!(Set-Environment)){
        throw 'Failed to configure environment.'
    }else{
        $Continue = $true
        $Tries = 1
        $InstalledUpdates = @()
        $RebootRequired = $false
        while($Continue -and $Tries -lt 4){
            Write-Host 'Checking updates.'
            Get-WindowsUpdate -IgnoreReboot -OutVariable AvailableUpdates | Out-Host
            if(!$AvailableUpdates){
                Write-Host 'No updates found.'
                break
            }
            $UpdateTest = Compare-Object -ReferenceObject $InstalledUpdates -DifferenceObject $AvailableUpdates.Title -IncludeEqual
            if($UpdateTest.SideIndicator -contains '=>'){
                Write-Host 'Installing updates.'
                Install-WindowsUpdate -AcceptAll -IgnoreReboot -OutVariable InstallResult | Out-Host
                if($InstallResult.ReboorRequired -contains 'True'){
                    $RebootRequired = $true
                    if($AutoReboot){
                        Restart-Computer -Force
                    }
                }
            }else{
                $Continue = $false
            }
            $InstalledUpdates += ($InstallResult | Where-Object{$_.Result -ne 'Failed'}).Title
            if($InstallResult.Result -contains 'Failed'){
                $Tries++
                if($Tries -eq 3){
                    Throw "Failed to installed updates 3 times."
                }
            }
        }
        Write-Host 'SuccessFully installed updates.'
    }
    If($RebootRequired){
        Write-Host 'You need to restart this computer in order to finalize the installation.' -ForegroundColor Yellow
    }

        <#
        .SYNOPSIS
        Installs Windows updates.

        .DESCRIPTION
        Downloads and installs available Windows updates.

        .PARAMETER AutoReboot
        Will restart the computer if an update requires it and will continue updating once 
        logged in.
        The shortcut will be automatically removed if no additionnal updates are found.

        .INPUTS
        None. You can't pipe objects to Update-Computer.

        .OUTPUTS
        Host prompts regarding the state of the update installation.
    #>
}

if($Auto){
    Update-Computer -AutoReboot
}Else{
    Update-Computer
}

<#
    .SYNOPSIS
    Installs the updates on the host computer.

    .DESCRIPTION
    Prepares the host computer and installs the PSWindowsUpdate module.
    Installs updates and restarts the computer if requested to.

    .PARAMETER Auto
    Will automatically restart the computer if the installed updates require it,
    and will create a shortcut within the startup folder in order to start the script
    again once rebooted.

    .INPUTS
    None. You can't pipe objects to WindowsUpdate.ps1.
#>

"[WindowsUpdate End]" | Add-LogMessage $LogFile
