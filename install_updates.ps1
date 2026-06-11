#Requires -Modules ActiveDirectory
<#
.SYNOPSIS
    Installs Windows Updates on all AD computers via PSWindowsUpdate.
.NOTES
    Run as Administrator. Requires WinRM enabled on target machines.
#>

Import-Module ActiveDirectory -ErrorAction Stop

$Computers = Get-ADComputer -Filter * | Select-Object -ExpandProperty Name

if ($Computers.Count -eq 0) {
    Write-Warning "No computers found in Active Directory."
    exit 0
}

Write-Host "Found $($Computers.Count) computers. Starting update deployment..." -ForegroundColor Cyan

foreach ($Computer in $Computers) {

    Write-Host "Installing updates on $Computer ..." -ForegroundColor Yellow

    if (-not (Test-Connection -ComputerName $Computer -Count 1 -Quiet)) {
        Write-Warning "$Computer is unreachable. Skipping."
        continue
    }

    try {
        Invoke-Command -ComputerName $Computer -ScriptBlock {

            if (-not (Get-Module -ListAvailable -Name PSWindowsUpdate)) {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -ErrorAction Stop | Out-Null
                Install-Module PSWindowsUpdate -Force -Confirm:$false -ErrorAction Stop
            }

            Import-Module PSWindowsUpdate -ErrorAction Stop
            Get-WindowsUpdate -MicrosoftUpdate -AcceptAll -Install -AutoReboot -ErrorAction Stop

        } -ErrorAction Stop

        Write-Host "$Computer : completed successfully." -ForegroundColor Green

    } catch {
        Write-Host "$Computer : FAILED - $($_.Exception.Message)" -ForegroundColor Red
    }
}

Write-Host "Update deployment finished." -ForegroundColor Cyan
