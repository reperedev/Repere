# Administration

*[Français](../fr/administration.md) · [Back to the README](../../README.en.md)*

To install Repère for a team, set it up, and know what it asks of the domain.

## Installing for a team

A release's zip holds everything needed: extract it to a shared folder or on each computer, and hand out a shortcut to **Repère.cmd**. Repère.cmd:

- finds a PowerShell 7.5 or later, and offers to install it with winget when there's none;
- unblocks the downloaded files, so that Windows doesn't refuse to run them;
- starts Repère without a console window.

**In a shared folder, technicians should only be able to read it.** Anyone who can change Repère's files runs their own code with the rights of each technician who opens it: their LAPS passwords, BitLocker keys and password resets. Give write access only to whoever publishes Repère. Before extracting the zip, unblock it (right-click › Properties › Unblock), so that its files aren't marked as downloaded: Repère.cmd can't unmark them in a folder its user can't write to, though Repère still starts.

Each person keeps their own settings (see below). Repère acts with the rights of whoever opens it: it needs no service account and nothing installed on the domain controllers.

## Launch options

They go in the shortcut's target, after `Repère.cmd`:

```
"C:\Tools\Repere\Repère.cmd" -Domains a.local,b.local
```

| Option | Effect |
|---|---|
| `-Domains a.local,b.local` | The domains offered. By default, the whole forest. |
| `-MoveRoots "OU=Workstations,DC=…;OU=Kiosks,DC=…"` | Limits **Move to…** to these OUs, instead of those in **Settings**. Handy for a shared shortcut. |
| `-Language fr` or `-Language en` | Repère in French or in English. Without it, Repère uses the language chosen in **Settings**, or Windows's on the first start. |
| `-NoUpdateCheck` | Doesn't look for a new version. |

A list is written without spaces after the commas.

## What the domain must allow

Repère needs no more rights than the console: each action works if your account can do it in *Active Directory Users and Computers*.

| To | You need |
|---|---|
| Search | to read AD (any domain user). |
| Edit the description, move, enable, disable, delete | the matching rights on the computer's OU. |
| BitLocker keys | to read BitLocker recovery information; deleting it needs the right to delete those objects. |
| LAPS password | to read these computers' LAPS password and, for encrypted Windows LAPS, to decrypt it. |
| Users: unlock, new password, groups | the rights delegated to support on these accounts and groups. |
| Users: delete from AD | *Delete* on these accounts, or *Delete User objects* on their OU; and *Delete subtree* for an account that holds objects (ActiveSync devices…). See [Deleting users](#deleting-users). |
| Remote tools, Specifications, Restart | to be an administrator of the computer. Specifications and Remote PowerShell use WinRM, or DCOM. |
| Next name with SCCM, Specifications read from SCCM | the Configuration Manager console on the computer Repère runs on, and read access to SCCM. |
| DHCP, Network (DHCP) card | the RSAT DHCP Server tools on the computer Repère runs on, and the *DHCP Users* group on each server to read. See [DHCP](#dhcp). |

### WinRM

**Specifications**, **Remote PowerShell** and **Force policy update** go through WinRM. When it isn't on on the target computer, Repère offers to turn it on for the operation, then puts it back as it was. **Read over DCOM** reads the specifications without WinRM.

### Take control

You need to be an administrator of the computer, and:

- the policy *Set rules for remote control of Remote Desktop Services user sessions* (Computer Configuration › Administrative Templates › Windows Components › Remote Desktop Services › Remote Desktop Session Host › Connections);
- `AllowRemoteRPC = 1` (DWORD) in `HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server`, to list the sessions;
- the *Remote Desktop - Shadow (TCP-In)* firewall rule.

### Deleting users

Repère reads each account and deletes it on its domain's PDC, as for its other user changes. To tell whether an account is in a protected group, nested ones included, it reads its `tokenGroups` attribute: a hardened domain may refuse it, and the confirmation then says *Protected groups not checked*. That isn't an error.

Restoring a deleted account takes more than deleting it: by default, only domain admins can see the **Deleted Objects** container and hold the *Reanimate Tombstones* right on the domain. Those rights can be delegated (`dsacls`), but Repère doesn't assume they are: the confirmation says a domain admin can restore the account, not whoever deletes it.

On the domain controller, each delete leaves event 4726 (*A user account was deleted*) in the Security log, and 5141 (*A directory service object was deleted*) when directory service changes auditing is on. The record Repère saves before each delete isn't an audit log: see the [guide](guide.md#delete-from-ad).

### DHCP

The **DHCP** page and the **Network (DHCP)** card in Properties read the servers with the *DhcpServer* PowerShell module. Repère changes nothing on the servers.

- **Tools**: on the technician's computer, the RSAT DHCP Server tools, which provide the module: `Add-WindowsCapability -Online -Name Rsat.DHCP.Tools~~~~0.0.1.0`. Nothing to install on the servers.
- **Rights**: reading is enough. The technician's account must be a member of the *DHCP Users* group on each server to read. Whether that's enough depends on the site: see the probe, below.
- **Network**: the module reads the servers remotely over RPC, as the DHCP console does, not over WinRM: it calls the DHCP WMI provider on the technician's own computer (which comes with the RSAT tools), which calls the server. The firewall must let RPC through from the computer to each DHCP server (TCP 135 and the dynamic RPC ports). To check, run `Get-DhcpServerv4Scope -ComputerName SERVER-NAME` from the computer.
- **Servers**: those AD authorizes as DHCP servers. A server that isn't there doesn't show.
- **Load**: on demand only, nothing in the background or at intervals. On the page, one read at a time per server (the Properties card reads apart, with reads of its own), the servers side by side (four at most), and what was read is kept until **Refresh all** (one scope alone: **Refresh**, F5; the card: F5 in Properties). A list of servers that couldn't be read is read again after 5 minutes, and a server that failed the card isn't asked again for 5 minutes. Each server of a failover pair gives its scopes (three small calls each); only a scope's leases and reservations are read through one of the two: the first by name that answers, the other only if it fails. Lease names are looked up in AD, 50 a query and per domain.
- **Choice**: the servers added are kept in `parametres.json`, under `DhcpAdded`; a server new in AD is read only once added. When AD authorizes only one or two, they're all read.

Check the read on site before you rely on it. `tools\Test-DhcpRead.ps1` is a single file, to copy to the computer and run as the technician: `pwsh -NoProfile -ExecutionPolicy Bypass -File Test-DhcpRead.ps1`. It only reads. It says how the module loads, what each authorized server answers (or its refusal), how long each read takes and which time limits would suit. It prints no server, address or name: numbers, durations and error codes, which can be pasted in a ticket. Read the output before you paste it. `-Server` reads one server only.

## Where Repère keeps its settings

In `%APPDATA%\Repere`, one file per part, so that a damaged file only loses its own:

| File | Holds |
|---|---|
| `apparence.json` | the mode, the theme and your themes, the font, the text size, the density |
| `parametres.json` | **Move to**, the SCCM site, the language, the DHCP servers added (`DhcpAdded`), and the last version started, to show **What's new** once per update |
| `recherche.json` | the domain, the search type and the recent searches |
| `redemarrage.json` | the delay and message of **Restart…** |
| `motdepasse.json` | the password choice, how many words a generated password has, and the default password, encrypted for your Windows account |
| `prochainnom.json` | the recent patterns, the domains checked and the options of **Next name…** |
| `accesrapide.json` | the actions pinned in **Quick access**, at the top of the right-click menu, in their order |
| `fenetre.json` | the window's size and place, and the page shown |
| `domaines.json` | the forest's domains read last time, to start without waiting for the domain controller |

Deleting a file while Repère is closed puts its part back to the defaults. A file that can't be read is kept as it is, and set aside as `.illisible` at the next save.

Next to them, the `Suppressions` folder keeps the record of each user deleted from AD, one JSON file per account. They hold personal data: those over a year old are deleted at the next deletion. If you remove Repère from a computer, delete this folder too. See the [guide](guide.md#delete-from-ad).

## Updates

At startup, Repère asks GitHub for the latest release; if there's a newer one, a dot shows on **Settings**, with a link to download it. Nothing installs on its own: replace the folder with the new zip's, and the settings stay. `-NoUpdateCheck` turns this check off.

## For developers

The repository also holds what the zip doesn't:

- `src\FakeAD`: a sample AD to try Repère without a domain (`-FakeAD`, from the repository only);
- `tests`: the unit tests (Pester) and the UI tests (`Test-RepereUI.ps1`);
- `tests\Test-Changed.ps1`: runs only the unit tests of the files changed on the branch, and names the UI sessions that go through them (`-UI` runs them too). `tests\TestMap.psd1` says which tests go with each file;
- `.githooks\pre-push`: before each push, runs the quick checks (`tests\Test-Changed.ps1 -Quick`, about 20 seconds). Turn it on once in each clone with `git config core.hooksPath .githooks`; `git push --no-verify` skips it;
- `tests\Capture-Docs.ps1`: takes this documentation's screenshots again, in French and in English (`-Language en`);
- `tools\Test-DhcpRead.ps1`: the DHCP read probe described above, tried on a sample DhcpServer module (`src\FakeAD\FakeDhcp.psm1`);
- `tools\New-RepereRelease.ps1`: builds a release's zip and its notes, taken from the [changelog](../../CHANGELOG.md), in French. The version must also be in [CHANGELOG.en.md](../../CHANGELOG.en.md), which **What's new** shows in English.
