<#
.SYNOPSIS
    Offboards a leaver from Active Directory.
.DESCRIPTION
    Records the user's groups, disables the account, resets the password to a random value,
    removes every group except the primary group (Domain Users), stamps the description with
    the date and ticket number, and moves the account to the Disabled Users OU.
    Stops at the first error so it never reports success after a failed step.
    Active sessions are ended separately with quser and logoff.
.EXAMPLE
    .\Remove-LabUser.ps1 -SamAccountName nkelly -Ticket 646273
#>
param(
    [Parameter(Mandatory)] [string]$SamAccountName,
    [Parameter(Mandatory)] [string]$Ticket,
    [string]$LogPath = "C:\Scripts\Logs\offboarding.log"
)
$ErrorActionPreference = 'Stop'   # added after the first run reported success despite a failed step
Import-Module ActiveDirectory
$disabledOu = "OU=Disabled Users,OU=LabCompany,DC=lab,DC=local"
$user = Get-ADUser $SamAccountName -Properties MemberOf

# 1. Record group memberships first, so access can be restored if HR made a mistake
$groups = $user.MemberOf | ForEach-Object { (Get-ADGroup $_).Name }
Add-Content $LogPath "$(Get-Date -Format s) $SamAccountName groups before removal: $($groups -join ', ')"

# 2. Disable the account and reset the password to something random
Disable-ADAccount $user
$random = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 20 | ForEach-Object { [char]$_ }) + '#9'
Set-ADAccountPassword $user -Reset -NewPassword (ConvertTo-SecureString $random -AsPlainText -Force)

# 3. Remove every group except Domain Users
foreach ($g in $user.MemberOf) {
    Remove-ADGroupMember -Identity $g -Members $user -Confirm:$false
}

# 4. Stamp the account and move it
Set-ADUser $user -Description "Leaver $(Get-Date -Format yyyy-MM-dd), ticket $Ticket"
Move-ADObject $user.DistinguishedName -TargetPath $disabledOu

Add-Content $LogPath "$(Get-Date -Format s) OFFBOARDED $SamAccountName (ticket $Ticket)"
Write-Host "$SamAccountName offboarded. Now end any active sessions." -ForegroundColor Yellow
