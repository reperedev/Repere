# Troubleshooting

*[Français](../fr/depannage.md) · [Back to the README](../../README.en.md)*

Each heading is the exact message, or what you see. Look for it on the page with Ctrl+F.

<!-- index -->
**[At startup](#at-startup)**

- [Repère requires PowerShell 7.5 or later](#repère-requires-powershell-75-or-later)
- [ActiveDirectory module not found](#activedirectory-module-not-found)
- [This computer isn't joined to a domain](#this-computer-isnt-joined-to-a-domain)
- [WMI isn't answering](#wmi-isnt-answering)
- [Unknown launch option](#unknown-launch-option)
- [Couldn't read the forest's domains](#couldnt-read-the-forests-domains)
- [Nothing opens after the double-click](#nothing-opens-after-the-double-click)
- [The startup screen's bar doesn't move](#the-startup-screens-bar-doesnt-move)

**[Searching](#searching)**

- [No computers found](#no-computers-found)
- [Narrow the search to see them all](#narrow-the-search-to-see-them-all)
- [No answer from…](#no-answer-from)
- [A name from the list isn't found](#a-name-from-the-list-isnt-found)

**[Acting on a computer](#acting-on-a-computer)**

- [Offline](#offline)
- [WinRM isn't enabled](#winrm-isnt-enabled)
- [Access denied](#access-denied)
- [another computer answered to this name: its address in the DNS is probably stale](#another-computer-answered-to-this-name-its-address-in-the-dns-is-probably-stale)
- [Take control doesn't work](#take-control-doesnt-work)
- [No BitLocker key, or no LAPS password](#no-bitlocker-key-or-no-laps-password)
- [Left out](#left-out)
- [Couldn't check SCCM](#couldnt-check-sccm)

**[Changes in AD](#changes-in-ad)**

- [the change may have been made, check](#the-change-may-have-been-made-check)
- [the password may have been reset](#the-password-may-have-been-reset)
- [Quit Repère now?](#quit-repère-now)

**[DHCP](#dhcp)**

- [DhcpServer module not found: install the RSAT DHCP Server tools.](#dhcpserver-module-not-found-install-the-rsat-dhcp-server-tools)
- [the DhcpServer module won't load](#the-dhcpserver-module-wont-load)
- [access denied (DHCP Users)](#access-denied-dhcp-users)
- [the server isn't answering](#the-server-isnt-answering)
- [the DHCP Server service isn't running](#the-dhcp-server-service-isnt-running)
- [no answer within 30 seconds](#no-answer-within-30-seconds)
- [error N, or the server's answer couldn't be read](#error-n-or-the-servers-answer-couldnt-be-read)
- [No server added: add one on the left.](#no-server-added-add-one-on-the-left)
- [No DHCP server is authorized in AD.](#no-dhcp-server-is-authorized-in-ad)
- [… AD entries without a FQDN, never read](#-ad-entries-without-a-fqdn-never-read)
- [Server list can't be read](#server-list-cant-be-read)
- [Scope can't be read](#scope-cant-be-read)
- [Exclusions not read: … An address shown as free may be excluded.](#exclusions-not-read--an-address-shown-as-free-may-be-excluded)
- [Scope too large for the map.](#scope-too-large-for-the-map)
- [No scope can be read: the reason is on the left.](#no-scope-can-be-read-the-reason-is-on-the-left)
- [No scope and no server added contains…](#no-scope-and-no-server-added-contains)
- [No scope on the servers added holds 10.0.9.20](#no-scope-on-the-servers-added-holds-100920)
- [DHCP-03 couldn't be read.](#dhcp-03-couldnt-be-read)
- [A line "DHCP-02: …" under two servers in failover](#a-line-dhcp-02--under-two-servers-in-failover)
- [No lease for … on the DHCP servers added](#no-lease-for--on-the-dhcp-servers-added)
- [No IPv4 address in DNS for…](#no-ipv4-address-in-dns-for)
- [DNS gives … for …: an old record?](#dns-gives--for--an-old-record)
- [Address declined by a client: an address conflict?](#address-declined-by-a-client-an-address-conflict)
- [Not read](#not-read)
- [The Network (DHCP) card isn't there](#the-network-dhcp-card-isnt-there)

**[Settings](#settings)**

- [parametres.json can't be read](#parametresjson-cant-be-read)
- [in use by another program, defaults used](#in-use-by-another-program-defaults-used)
- [Repère isn't in the right language](#repère-isnt-in-the-right-language)
- [Put everything back to the defaults](#put-everything-back-to-the-defaults)

**[Anything else?](#anything-else)**
<!-- /index -->

## At startup

### Repère requires PowerShell 7.5 or later

Repère.cmd offers to install it with winget: answer **Y**. Without winget, install it from the Microsoft Store, then start Repère.cmd again.

### ActiveDirectory module not found

Install the RSAT tools for Active Directory. On Windows 10 and 11: Settings › System › Optional features › Add a feature › *RSAT: Active Directory Domain Services tools*.

### This computer isn't joined to a domain

Open Repère on a computer in the domain: it needs Active Directory.

### WMI isn't answering

Restart the *Windows Management Instrumentation* service (Winmgmt), or the computer. Without WMI, Repère can't tell whether the computer is joined to a domain.

### Unknown launch option

The shortcut's target has an option Repère doesn't know, or a list with spaces. Write `-Domains a.local,b.local`. See the [options](administration.md#launch-options).

### Couldn't read the forest's domains

At the very first start, Active Directory didn't give the list of domains. The window says why.

- Connect to the network or the VPN, then click **Try again**.
- Or click **Continue with** your own domain alone. The others are added if the forest answers later.

After that, Repère uses the last list it read and doesn't ask again.

### Nothing opens after the double-click

Wait about fifteen seconds: the first start after Windows starts takes longer. If the startup screen doesn't show, open a command prompt in Repère's folder and run this command to read the message:

```
pwsh -ExecutionPolicy Bypass -File "src\Repere - Recherche PC AD par description.ps1"
```

### The startup screen's bar doesn't move

This isn't a problem: Windows' animations are turned off (Settings › Accessibility › Visual effects).

Over Remote Desktop, Windows turns them off too. To get them back: Remote Desktop Connection › Show Options › Experience, then the fastest speed, or *Menu and window animation*.

## Searching

### No computers found

The message says where Repère looked. Try:

- **Search all domains**;
- another search type;
- **Remove the advanced criteria**, if **Advanced** is on.

### Narrow the search to see them all

There are more results than the limit. Add letters, or click **Show all**: it may take a while.

### No answer from…

A domain didn't answer in time. The other domains' results still show. Search again with F5.

### A name from the list isn't found

Search for it without a domain (`ORD-01`, not `DEMO\ORD-01$`), or in **All domains**.

## Acting on a computer

### Offline

The computer is off, off the network, or blocked by a firewall. **Check online** tests it again.

### WinRM isn't enabled

Click **Enable WinRM**: Repère turns it on for the operation, then puts it back as it was. For Specifications, **Read over DCOM** does without it, more slowly.

What this leaves on the computer in the meantime: [Administration](administration.md#winrm).

### Access denied

Your account doesn't have this right on this computer or in this OU. Ask your domain administrator: see [Rights](administration.md#rights).

### another computer answered to this name: its address in the DNS is probably stale

DNS gives this name the address of another computer (Kerberos error 0x80090322).

- Fix or delete the record in DNS. Cleaning up stale records (*scavenging*) keeps it from happening again.
- In the meantime, reach the computer by its IP address.

The same message, under a DHCP server, has the same cause.

### Take control doesn't work

The domain is probably missing a setting: see [Administration](administration.md#take-control).

### No BitLocker key, or no LAPS password

Either AD has none for this computer, or your account isn't allowed to read them. An encrypted Windows LAPS password also takes the right to decrypt it.

### Left out

Repère doesn't touch these computers or accounts:

- **Computers**: domain controllers and the computer Repère is running on. A computer protected from accidental deletion is neither moved nor deleted.
- **Users**, for a deletion: your account, built-in accounts, interdomain trust accounts and accounts protected from accidental deletion.

### Couldn't check SCCM

The reason follows. Most often: the site isn't set, the Configuration Manager console is missing on this computer, or your account can't read SCCM. **Test**, in **Settings › SCCM**, helps find which. The names offered then come from AD alone.

## Changes in AD

### the change may have been made, check

The domain controller didn't answer in time, so Repère can't tell whether it made the change. Read the account again before you start over: F5 in its **Properties**, or a new search.

### the password may have been reset

The domain controller didn't answer in time. **Keep the password shown**: if the reset went through, it's the right one, and Repère doesn't keep it anywhere. Open the person's **Properties** and press F5: the date the password was last changed tells you. If it hasn't changed, start again.

### Quit Repère now?

Changes are still being made in AD. **Cancel** lets them finish. With **Quit anyway**, they may stop partway, with no report: check them in AD afterwards.

## DHCP

After a fix, **Refresh all** (Ctrl+F5) reads the page again, and F5 reads the **Properties** again. To see what each server answers: [Test-DhcpRead.ps1](administration.md#dhcp).

### DhcpServer module not found: install the RSAT DHCP Server tools.

Run this command as an administrator, then click **Refresh**:

```
Add-WindowsCapability -Online -Name Rsat.DHCP.Tools~~~~0.0.1.0
```

### the DhcpServer module won't load

Reinstall the RSAT DHCP Server tools. `Import-Module DhcpServer`, in PowerShell 7, shows the whole error.

### access denied (DHCP Users)

Ask to join this server's *DHCP Users* group, then **sign in to Windows again**: the group only counts from then on.

### the server isn't answering

The server is off, its name isn't in DNS, or a firewall blocks RPC (TCP 135 and the dynamic RPC ports). To check from your computer:

```
Get-DhcpServerv4Scope -ComputerName SERVER-NAME
```

The other servers still show.

### the DHCP Server service isn't running

Start the *DHCP Server* service on that server, then click **Refresh all**.

### no answer within 30 seconds

The server is too slow, and Repère gave up on this reading. The number of seconds [depends on the reading](reference.md#load-and-time-limits). Try again with **Refresh all**; `Test-DhcpRead.ps1` measures the times on your site.

### error N, or the server's answer couldn't be read

A less common error. `Test-DhcpRead.ps1 -Detail` shows all of it.

### No server added: add one on the left.

Click **Add or remove servers…** and check the ones to read.

### No DHCP server is authorized in AD.

Authorize the server in the DHCP console. Repère only reads those in AD.

### … AD entries without a FQDN, never read

AD authorizes these servers under an IP address or a short name. Repère doesn't query them: your credentials could go to another machine. **Show all** names them.

- **The server no longer exists** (the most common case): remove the entry with `Remove-DhcpServerInDC`.
- **It exists**: authorize it under its full name, `Add-DhcpServerInDC -DnsName dhcp-01.domain.local -IPAddress …`, then remove the old entry.

Then click **Refresh all**. If no entry has a full name, the page says **No DHCP server has a FQDN in AD**.

### Server list can't be read

AD didn't give the list; the reason follows. Fix it, then click **Refresh**.

### Scope can't be read

The reason follows: it's one of those on this page. After a fix, **Refresh** (F5) reads just this scope again.

### Exclusions not read: … An address shown as free may be excluded.

In **Addresses**, the leases and reservations show, but not the exclusions: a **Free** square may be an excluded address. The reason follows: it's one of those on this page, for example [the server isn't answering](#the-server-isnt-answering) or [access denied](#access-denied-dhcp-users). After a fix, **Refresh** (F5) reads the scope and its exclusions again. Until then, each **Free** square you choose reminds you that it may be excluded.

### Scope too large for the map.

**Addresses** has no map beyond a /14. **Leases** and **Reservations** still show what the scope has.

### No scope can be read: the reason is on the left.

Read the reason under the server's name, in the list on the left: it's one of those on this page.

### No scope and no server added contains…

The box on the left doesn't search the leases. For a name or a MAC address, open the scope, then type it in **Filter results**, on the right. The **Filter … for …** button, under the box, does it for you.

### No scope on the servers added holds 10.0.9.20

No server added has this address, so none was asked. If one of them should have it, add it (**Add or remove servers…**). Otherwise, it's a static address or a VPN.

### DHCP-03 couldn't be read.

The search doesn't know this server's scopes. Clear it: the reason is under the server's name, on the left.

### A line "DHCP-02: …" under two servers in failover

One of the two answered, and its scopes show. The line says why the other didn't.

### No lease for … on the DHCP servers added

No server added has a lease for the address DNS gives the computer. There are three possible causes: the lease expired, the address is static, or its server isn't added. The servers that didn't answer are named underneath.

### No IPv4 address in DNS for…

DNS doesn't know the computer: it may have been off for a long time. **This computer has no DNS name** means that AD has no name to look for.

### DNS gives … for …: an old record?

The lease for this address belongs to another device, named under **Name in DHCP**. Fix the computer's record in DNS.

### Address declined by a client: an address conflict?

A device found the address already in use, often by another one set up with a static address. Find out which.

### Not read

The reading failed. The reason follows: it's one of those on this page.

### The Network (DHCP) card isn't there

Open the **DHCP** page (Ctrl+4): it says why. The card hides when:

- the RSAT DHCP Server tools are missing;
- Repère has already read AD's list of servers, and no server is added;
- AD authorizes no server, or didn't give the list.

If the list hasn't been read yet, the card is there, and **Read the lease** gives the reason.

## Settings

### parametres.json can't be read

The file was edited by hand and has a mistake. Repère uses the defaults and leaves it alone. Fix it in `%APPDATA%\Repere`. If you save a setting first, it's set aside as `parametres.json.illisible`.

### in use by another program, defaults used

A backup, an antivirus or a sync is holding a file in `%APPDATA%\Repere`. Repère doesn't overwrite it, and saves nothing to it in the meantime. Wait for the program to finish, or exclude this folder from its scan, then start Repère again.

### Repère isn't in the right language

**Settings › Appearance › Language**, then **Restart Repère**.

### Put everything back to the defaults

Close Repère, then delete [the topic's file](administration.md#where-repère-keeps-its-settings) in `%APPDATA%\Repere`.

## Anything else?

Open an issue in the [Issues](https://github.com/reperedev/Repere/issues), with the exact message and what you were doing.
