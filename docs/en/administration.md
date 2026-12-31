# Administration

*[Français](../fr/administration.md) · [Back to the README](../../README.en.md)*

To install Repère for a team, set it up, and know what it asks of the domain.

- [Install for a team](#install-for-a-team)
- [Launch options](#launch-options)
- [Rights](#rights)
- [WinRM](#winrm)
- [Take control](#take-control)
- [Deleting users](#deleting-users)
- [SCCM](#sccm)
- [DHCP](#dhcp)
- [Where Repère keeps its settings](#where-repère-keeps-its-settings)
- [Updates](#updates)

## Install for a team

1. **Unblock the zip** before you extract it: right-click › Properties › Unblock.
2. Extract it to a shared folder, or on each computer.
3. In a shared folder, **give technicians read access only**.
4. Hand out a shortcut to **Repère.cmd**.

> **Anyone who can change Repère's files acts with the rights of every technician who opens it**: LAPS passwords, BitLocker keys, password resets. Give write access only to whoever publishes Repère.

Repère.cmd finds PowerShell 7.6 or later, offers to install it with winget if it's missing, unblocks the files and starts Repère without a console window. It can't unblock them in a read-only folder, hence step 1. Repère still starts without that step.

Nothing to install on the domain controllers, and no service account. Each person keeps [their own settings](#where-repère-keeps-its-settings).

## Launch options

Add them to the shortcut's target, after `Repère.cmd`:

```
"C:\Tools\Repere\Repère.cmd" -Domains a.local,b.local
```

| Option | Effect |
|---|---|
| `-Domains a.local,b.local` | The domains offered. By default, the whole forest. |
| `-MoveRoots "OU=Workstations,DC=…;OU=Kiosks,DC=…"` | Limits **Move to…** to these OUs, instead of those in **Settings**. |
| `-Language fr` or `-Language en` | The language. Without it: the one in **Settings**, or Windows' own at the first start. |
| `-NoUpdateCheck` | Doesn't look for a new version. |

A list is written without spaces after the commas.

## Rights

Repère acts with the rights of whoever opens it. An action works if their account can do it in *Active Directory Users and Computers*.

| To | You need |
|---|---|
| Search | to read AD: any domain user can |
| Edit the description, move, enable, disable or delete a computer | those rights on its OU |
| BitLocker keys | to read BitLocker recovery information; to delete a key, the right to delete those objects |
| LAPS password | to read the computer's LAPS password, and to decrypt it if Windows LAPS encrypts it |
| Unlock an account, give a password, change groups | those rights, delegated on these accounts and groups |
| Delete a user | see [below](#deleting-users) |
| Remote tools, Specifications, Restart | to be an administrator of the computer |
| SCCM inventory, Next name with SCCM | see [SCCM](#sccm) |
| DHCP | see [DHCP](#dhcp) |

## WinRM

**Specifications** and **Remote PowerShell** go through WinRM. If it isn't on, Repère offers to turn it on for the operation, then puts it back as it was. **Read over DCOM** does without it, for Specifications.

**While WinRM is on**, the computer has a firewall rule and a scheduled task, both named `Repere-WinRM-<user>`. The rule only lets in the technician's computer. When the last window or terminal that uses WinRM closes, Repère runs the task: it removes the rule, puts WinRM back as it was, then deletes itself. If Repère can't, the task runs by itself after a few hours, or at the computer's next startup. If another technician is still using WinRM there, it stays on until they're done.

**Force policy update (gpupdate)** works without WinRM. With the Group Policy Management tools (GPMC) on the technician's computer, it covers the computer and each open session. Without them, or if that fails, it updates the computer only, through a temporary scheduled task (over WinRM, or else DCOM).

## Take control

You need to be an administrator of the computer, and:

1. The policy *Set rules for remote control of Remote Desktop Services user sessions*, in Computer Configuration › Administrative Templates › Windows Components › Remote Desktop Services › Remote Desktop Session Host › Connections.
2. `AllowRemoteRPC = 1` (DWORD) in `HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server`, to list the sessions.
3. The *Remote Desktop - Shadow (TCP-In)* firewall rule.

## Deleting users

**To delete**: *Delete* on the accounts, or *Delete User objects* on their OU. An account that holds objects, such as ActiveSync devices, also needs *Delete subtree*.

**To restore**, it takes more. By default, only domain admins can see **Deleted Objects** and hold the *Reanimate Tombstones* right. Those rights can be delegated with `dsacls`.

**In the domain controller's Security log**, each deletion leaves event 4726. Event 5141 comes with it if directory service changes auditing is on.

**"Protected groups not checked"**, in the confirmation, isn't an error: a hardened domain may refuse the reading of `tokenGroups`.

**"DnsAdmins membership not checked"**: Repère couldn't look this group up in the domain. Check yourself that the account isn't a member of it before you delete it.

What Repère reads and saves before it deletes: [Reference](reference.md#delete-a-user).

## SCCM

Optional. SCCM does two things: it checks the names in **Next name**, and shows the inventory of a computer that's off in **Specifications**.

1. Install the Configuration Manager console on the computer Repère runs on.
2. Give the technician read access to SCCM.
3. In **Settings › SCCM**, enter the **Site code** and the **Server**: the SMS Provider, often the primary site server.
4. Say how often the site takes the hardware inventory. 7 days by default.
5. Click **Test**.

When Repère uses SCCM instead of the computer: [Reference](reference.md#specifications-and-sccm).

## DHCP

The **DHCP** page and the **Network (DHCP)** card only read. Nothing to install on the servers.

| You need | Details |
|---|---|
| **The tools** | RSAT DHCP Server, on the technician's computer: `Add-WindowsCapability -Online -Name Rsat.DHCP.Tools~~~~0.0.1.0` |
| **The rights** | Membership in the *DHCP Users* group of each server to read. |
| **The network** | RPC from the computer to each server: TCP 135 and the dynamic RPC ports, like the DHCP console. WinRM isn't used. |
| **The authorization** | Servers authorized in AD, under their full DNS name (FQDN). The others are never queried. |

**To check one server**, from the technician's computer:

```
Get-DhcpServerv4Scope -ComputerName SERVER-NAME
```

**To check the whole site**, copy [`Test-DhcpRead.ps1`](../../tools/Test-DhcpRead.ps1) to the computer (it's in the repository, not in the zip) and run it as the technician:

```
pwsh -NoProfile -ExecutionPolicy Bypass -File Test-DhcpRead.ps1
```

It only reads. It says whether the module loads, what each server answers, how long the readings take and which time limits would suit. Its output has no server, address or name, so it can go in a ticket; read it over first. `-Server` reads one server only.

The load on the servers and the time limits: [Reference](reference.md#dhcp).

## Where Repère keeps its settings

In `%APPDATA%\Repere`, one file per topic:

| File | Holds |
|---|---|
| `apparence.json` | the mode, the theme, your themes, the text and the density |
| `parametres.json` | the OUs of **Move to**, SCCM, the language, the DHCP servers added (`DhcpAdded`) and the last version started, for **What's new** |
| `recherche.json` | the domain, the search type and the recent searches |
| `redemarrage.json` | the delay and message of **Restart…** |
| `motdepasse.json` | the choices in **Passwords**, including the default password, encrypted for the Windows account |
| `prochainnom.json` | the recent patterns, the domains and the options of **Next name** |
| `accesrapide.json` | the actions pinned in **Quick access** |
| `fenetre.json` | the window's size, maximized or not, and the page shown |
| `domaines.json` | the forest's domains, to start without waiting for the domain controller |
| `version.json` | GitHub's last answer about new versions, asked again after a day |
| `pwsh.txt` | the PowerShell 7 that `Repère.cmd` found: its path, date and size, and the oldest version accepted |

- **To put one part back to the defaults**, close Repère and delete its file.
- A file that can't be read isn't lost: Repère sets it aside as `.illisible` at the next save.
- **The `Suppressions` folder** keeps the records of deleted users, with personal data. If you remove Repère from a computer, delete this folder too. See [Reference](reference.md#what-the-record-holds).

## Updates

At startup, Repère asks GitHub whether there's a newer version. If so, a dot shows on **Settings**, with a link to download it. Nothing installs on its own.

**To update**, replace the folder with the one from the new zip. The settings stay. `-NoUpdateCheck` turns the check off.
