<#
.SYNOPSIS
    Creates new starters in Active Directory from a CSV file.
.DESCRIPTION
    For each row: skips the user if the account already exists, otherwise creates it in the
    Users OU with a random temporary password, forces a password change at first sign-in,
    adds the user to their department group and logs the ticket number.
    The temporary password is shown on screen once and is never written to the log.
.EXAMPLE
    .\New-LabUsers.ps1 -CsvPath C:\Scripts\new-starters.csv
#>
param(
    [string]$CsvPath = "C:\Scripts\new-starters.csv",
    [string]$LogPath = "C:\Scripts\Logs\onboarding.log"
)
Import-Module ActiveDirectory
$ou = "OU=Users,OU=LabCompany,DC=lab,DC=local"
$chars = 'ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789'

foreach ($row in Import-Csv $CsvPath) {
    $sam = ($row.FirstName.Substring(0,1) + $row.LastName).ToLower()

    if (Get-ADUser -Filter "SamAccountName -eq '$sam'") {
        Add-Content $LogPath "$(Get-Date -Format s) SKIPPED $sam already exists (ticket $($row.Ticket))"
        continue
    }

    # Random temporary password; the user must change it at first sign-in
    $temp = (-join (1..12 | ForEach-Object { $chars[(Get-Random -Maximum $chars.Length)] })) + '#7'

    New-ADUser -Name "$($row.FirstName) $($row.LastName)" `
        -GivenName $row.FirstName -Surname $row.LastName `
        -SamAccountName $sam -UserPrincipalName "$sam@lab.local" `
        -Department $row.Department -Title $row.JobTitle `
        -Path $ou -Enabled $true -ChangePasswordAtLogon $true `
        -AccountPassword (ConvertTo-SecureString $temp -AsPlainText -Force)

    Add-ADGroupMember -Identity $row.Department -Members $sam

    Add-Content $LogPath "$(Get-Date -Format s) CREATED $sam in $($row.Department) (ticket $($row.Ticket))"
    Write-Host "$sam created. Temporary password: $temp" -ForegroundColor Green
}
