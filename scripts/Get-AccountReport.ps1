<#
.SYNOPSIS
    Weekly account health report: locked-out, inactive (30+ days) and password-expired users.
.DESCRIPTION
    Prints the report and saves it as a dated CSV in C:\Scripts\Logs.
    Disabled accounts are left out of the inactive list.
    Scheduled in Task Scheduler for every Monday at 08:00, running as SYSTEM.
#>
$out = "C:\Scripts\Logs\account-report-$(Get-Date -Format yyyy-MM-dd).csv"

$locked   = Search-ADAccount -LockedOut -UsersOnly
$inactive = Search-ADAccount -AccountInactive -TimeSpan 30.00:00:00 -UsersOnly | Where-Object Enabled
$expired  = Search-ADAccount -PasswordExpired -UsersOnly

$report = @()
$report += $locked   | Select-Object Name, SamAccountName, @{n='Issue';e={'Locked out'}}
$report += $inactive | Select-Object Name, SamAccountName, @{n='Issue';e={'No sign-in for 30+ days'}}
$report += $expired  | Select-Object Name, SamAccountName, @{n='Issue';e={'Password expired'}}

$report | Export-Csv $out -NoTypeInformation
$report | Format-Table -AutoSize
