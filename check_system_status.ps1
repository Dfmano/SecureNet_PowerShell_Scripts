#Requires -Modules ActiveDirectory
<#
.SYNOPSIS
    Reports pending Windows Updates across all AD computers.
.NOTES
    Run as Administrator. Requires WinRM enabled on target machines.
    Output is displayed as a table and exported to CSV.
#>

param(
    [string]$ReportPath = "C:\Reports\MissingUpdates.csv"
)

Import-Module ActiveDirectory -ErrorAction Stop

$ReportDir = Split-Path -Path $ReportPath -Parent
if (-not (Test-Path -Path $ReportDir)) {
    New-Item -ItemType Directory -Path $ReportDir -Force | Out-Null
}

$Computers = @(Get-ADComputer -Filter * | Select-Object -ExpandProperty Name)

if ($Computers.Count -eq 0) {
    Write-Warning "No computers found in Active Directory."
    exit 0
}

Write-Host "Found $($Computers.Count) computers. Checking update status..." -ForegroundColor Cyan

$Results = New-Object System.Collections.Generic.List[PSCustomObject]

foreach ($Computer in $Computers) {

    Write-Host "Checking $Computer ..." -ForegroundColor Cyan

    if (-not (Test-Connection -ComputerName $Computer -Count 1 -Quiet)) {
        Write-Warning "$Computer is unreachable. Skipping."
        $Results.Add([PSCustomObject]@{
            Computer = $Computer
            KB       = "UNREACHABLE"
            Title    = "Host did not respond to ping"
            SizeMB   = ""
        })
        continue
    }

    try {
        $Updates = Invoke-Command -ComputerName $Computer -ScriptBlock {

            if (-not (Get-Module -ListAvailable -Name PSWindowsUpdate)) {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -ErrorAction Stop | Out-Null
                Install-Module PSWindowsUpdate -Force -Confirm:$false -ErrorAction Stop
            }

            Import-Module PSWindowsUpdate -ErrorAction Stop
            Get-WindowsUpdate -MicrosoftUpdate -IgnoreReboot -ErrorAction Stop

        } -ErrorAction Stop

        if ($Updates) {
            foreach ($Update in $Updates) {
                if ($Update.PSObject.Properties["MaxDownloadSize"]) {
                    $SizeMB = [math]::Round($Update.MaxDownloadSize / 1MB, 2)
                } else {
                    $SizeMB = ""
                }
                $Results.Add([PSCustomObject]@{
                    Computer = $Computer
                    KB       = $Update.KB
                    Title    = $Update.Title
                    SizeMB   = $SizeMB
                })
            }
            Write-Host "  $($Updates.Count) pending update(s) found." -ForegroundColor Yellow
        } else {
            $Results.Add([PSCustomObject]@{
                Computer = $Computer
                KB       = "None"
                Title    = "Fully Updated"
                SizeMB   = ""
            })
            Write-Host "  Fully updated." -ForegroundColor Green
        }

    } catch {
        $Results.Add([PSCustomObject]@{
            Computer = $Computer
            KB       = "ERROR"
            Title    = $_.Exception.Message
            SizeMB   = ""
        })
        Write-Host "  ERROR: $($_.Exception.Message)" -ForegroundColor Red
    }
}

Write-Host "--- Results ---" -ForegroundColor Cyan
$Results | Format-Table -AutoSize

try {
    $Results | Export-Csv -Path $ReportPath -NoTypeInformation -Force
    Write-Host "Report saved to: $ReportPath" -ForegroundColor Green
} catch {
    Write-Warning "Could not save CSV to $ReportPath - $_"
}
