# Schedules Get-AccountReport.ps1 for every Monday at 08:00, running as SYSTEM (no stored password)
$action  = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -File C:\Scripts\Get-AccountReport.ps1"
$trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday -At 8am
Register-ScheduledTask -TaskName "Weekly AD Account Report" -Action $action -Trigger $trigger -User "SYSTEM" -RunLevel Highest
