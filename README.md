# PowerShell AD User Automation – Service Desk Simulation

I turned the joiner and leaver tickets from my help desk into three PowerShell scripts that run on the domain controller:
- **Onboarding:** set up new starters from a CSV file.
- **Offboarding:** remove a leaver's access properly.
- **Weekly report:** list accounts that need attention.

Every run is logged against an osTicket ticket number, so each change can be traced back to the request that asked for it.

This builds on my [Active Directory Home Lab](https://github.com/akanji-code/active-directory-home-lab), and the tickets were logged in my [Help Desk Ticketing Lab](https://github.com/akanji-code/helpdesk-ticketing-lab).

## Lab setup

| Machine | OS | Role |
| --- | --- | --- |
| DC01 | Windows Server 2025 | Domain controller and DNS (`lab.local`), where the scripts run, 192.168.1.100 |
| PC01 | Windows 11 | Domain-joined client used to test the user side, 192.168.1.13 |
| HELPDESK01 | Ubuntu Server 24.04 | osTicket, where the tickets are raised and closed |

- **Hypervisor:** VirtualBox, with a DC01 snapshot taken before running any script.
- **OUs:** `LabCompany → Users`, `Groups`, `Computers` and `Disabled Users`.

## Scripts

| Script | What it does |
| --- | --- |
| [`scripts/New-LabUsers.ps1`](scripts/New-LabUsers.ps1) | Creates users from [`new-starters.csv`](scripts/new-starters.csv). It skips anyone who already exists, sets a random temporary password, forces a password change at first sign-in, adds the user to their department group and logs the ticket number. |
| [`scripts/Remove-LabUser.ps1`](scripts/Remove-LabUser.ps1) | Offboards a leaver. It logs the user's groups first, then disables the account, resets the password to a random value, removes all groups, stamps the description with the date and ticket, and moves the account to Disabled Users. |
| [`scripts/Get-AccountReport.ps1`](scripts/Get-AccountReport.ps1) | Reports locked-out accounts, enabled accounts with no sign-in for 30+ days, and expired passwords. It prints them on screen and saves them to a dated CSV. |
| [`scripts/Register-AccountReportTask.ps1`](scripts/Register-AccountReportTask.ps1) | Schedules the report for every Monday at 08:00, running as SYSTEM so no password is stored. |

Temporary passwords are shown on screen once and never written to a log or a ticket.

## Tickets resolved

### Ticket 1 – "Three new starters joining on Monday" (#796951)
- **Issue:** HR (Sherry Jimoh) raised one ticket for three new starters in Sales, HR and IT-Support.
- **Action:**
  1. Put the starters' details and the ticket number in `new-starters.csv`.
  2. Ran `New-LabUsers.ps1`.
  3. Ran it a second time, to prove it doesn't create duplicates.
- **Problem found:** the first run failed with "Missing closing ')'". A line had been damaged when it was pasted into Notepad, and retyping it fixed it.
- **Result:**
  - All three accounts were created in the right OU and department group.
  - The second run logged `SKIPPED` for all three.
  - At her first sign-in on PC01, Aoife was forced to change her password.
- **What I learned:** a script that's safe to run twice is much easier to trust. Also, check pasted code, because invisible characters can break it.

![Onboarding script run, temporary passwords blurred](screenshots/01-onboard-script-run.png)

![Onboarding log showing CREATED then SKIPPED with the ticket number](screenshots/02-onboarding-log.png)

![New user added to the Sales group](screenshots/03-new-user-group.png)

![Forced password change at first sign-in](screenshots/04-first-sign-in-password-change.png)

### Ticket 2 – "Ciaran Walsh is leaving" (#899036)
- **Issue:** HR reported a leaver, who was still signed in on PC01.
- **Action:** ran `Remove-LabUser.ps1 -SamAccountName cwalsh -Ticket 899036`.
- **Problem found:**
  - Steps 1 to 4 worked, but `Move-ADObject` failed with "the object's parent is either uninstantiated or deleted". The OU path line in my copy of the script was wrong.
  - I moved the account by hand with `Get-ADUser cwalsh | Move-ADObject -TargetPath "OU=Disabled Users,..."`, which proved the OU itself was fine. Then I retyped the line in the script.
  - **The bigger issue:** the script still printed "offboarded" after a failed step. I added `$ErrorActionPreference = 'Stop'`, so it now stops at the first error and never reports false success.
- **Result:** the account was disabled and left with Domain Users only. Its description reads "Leaver 2026-12-24, ticket 899036", and it sits in Disabled Users.
- **What I learned:** a script that hides its own errors is dangerous. In offboarding, a silent failure means a leaver keeps access.

![Leaver's groups before offboarding](screenshots/05-leaver1-groups-before.png)

![Move step failed, then fixed by hand](screenshots/06-leaver1-move-failed-and-fixed.png)

![Leaver after offboarding: Domain Users only, stamped, in Disabled Users](screenshots/07-leaver1-after.png)

### Ticket 3 – "Can't end a leaver's session remotely"
- **Issue:** to end the leaver's session from DC01, I ran `quser /server:PC01`. It failed with "Error 1707: The network address is invalid".
- **Investigation:**
  1. `ping PC01` resolved to the right IP address, 192.168.1.13, so DNS was fine. But it timed out.
  2. `Test-NetConnection PC01 -Port 445` failed.
  3. On PC01, `ipconfig /all` showed DC01 as the DNS server, and `Get-NetConnectionProfile` showed `DomainAuthenticated`. That ruled out DNS and the network profile.
  4. That left PC01's firewall. Windows 11 blocks incoming file-sharing traffic (SMB on port 445) and ping by default, and `quser` needs SMB.
- **Action:** created and linked a GPO, `Allow Remote Support - Workstations`, on the Computers OU:
  - It allows the predefined **File and Printer Sharing** inbound rules, scoped to DC01 (192.168.1.100) only.
  - It sets the registry value `AllowRemoteRPC = 1`, which lets remote tools list sessions.
- **Also hit:** PC01 lost its connection to DC01 for a while, and `gpupdate` failed with "lack of network connectivity to a domain controller". Once the connection was restored, the policy applied.
- **Result:**
  - Ping and port 445 both succeeded.
  - `quser /server:PC01` listed the signed-in user, and `logoff <ID> /server:PC01` ended the session remotely.
- **What I learned:** work through the layers in order: name resolution, then reachability, then the port, then the service. Open the firewall only to the management server, not the whole network.

![Ping, port 445, quser and logoff all working, with the GPO linked](screenshots/08-remote-session-fix.png)

### Ticket 4 – "Niamh Kelly is leaving" (#646273), clean run
- **Action:** ran the fixed script on a second leaver while she was signed in, then ended her session with `quser` and `logoff`.
- **Result:**
  - The script ran with no errors.
  - The log recorded her groups before removal (IT-Support) and an `OFFBOARDED` line with the ticket number.
  - The account ended up disabled, stamped and moved.
  - Her next sign-in attempt on PC01 got "Your account has been disabled".
- **Finding:** right after offboarding, the disabled leaver could still sign in once on PC01. The most likely cause: PC01 couldn't reach DC01 at that moment, and Windows saves a copy of each user's sign-in details on the PC, so it can let them in while DC01 can't be reached. When PC01 reconnected, DC01 blocked the account. In production I'd:
  - collect the device on the leaver's last day;
  - limit saved sign-ins with the GPO setting "Interactive logon: Number of previous logons to cache".

![Second leaver's groups before](screenshots/09-leaver2-groups-before.png)

![Clean offboarding run, then the session ended remotely](screenshots/10-leaver2-clean-run-and-logoff.png)

![Offboarding log for both leavers](screenshots/11-offboarding-log.png)

![Second leaver after offboarding](screenshots/12-leaver2-after.png)

![Leaver's sign-in blocked: account disabled](screenshots/13-leaver-sign-in-blocked.png)

### Ticket 5 – "Weekly report of accounts that need attention"
- **Action:**
  1. Locked one account on purpose, with wrong-password attempts on PC01.
  2. Ran `Get-AccountReport.ps1`.
  3. Scheduled it for every Monday at 08:00 with Task Scheduler.
  4. Ran the task once to test it.
- **Result:**
  - The report showed the locked account and the accounts with no sign-in for 30+ days, and saved them to a dated CSV.
  - The disabled leavers were left out of the inactive list, as intended.
  - The scheduled task finished with "The operation completed successfully (0x0)".
- **Improvement I'd make next:** most of the "inactive" accounts had never signed in at all. I'd report "never signed in" on its own line, because that usually means a new starter who hasn't started or an account created by mistake, which is a different action from a dormant account.

![Lockout test on PC01](screenshots/14-lockout-test.png)

![Account report, with real names blurred](screenshots/15-account-report.png)

![Weekly task scheduled and tested successfully](screenshots/16-scheduled-task.png)

## Skills demonstrated

- **Scripting:** PowerShell automation with the ActiveDirectory module (`New-ADUser`, `Disable-ADAccount`, `Move-ADObject`, `Search-ADAccount`), CSV input, logging and error handling.
- **Service desk process:** onboarding and offboarding linked to tickets, and remote session management with `quser` and `logoff`.
- **Troubleshooting and policy:** network troubleshooting in layers (DNS, ping, port test), and Group Policy for firewall rules and registry settings.
- **Security:** least privilege, protecting temporary passwords, and the risk of saved sign-ins on devices that leave the network.
- **Automation:** scheduled reporting with Task Scheduler.
