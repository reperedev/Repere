# Troubleshooting

*[Français](../fr/depannage.md) · [Back to the README](../../README.en.md)*

What Repère's messages mean, and what to do.

## At startup

**"Repère requires PowerShell 7.5 or later"**
Repère.cmd offers to install it with winget: answer **O** (Oui, yes). Without winget, install PowerShell 7.5 yourself (`winget install --id Microsoft.PowerShell --source winget`, or from the Microsoft Store), then start Repère.cmd again.

**"ActiveDirectory module not found"**
Install the RSAT tools for Active Directory. On Windows 10 and 11: Settings › System › Optional features › Add a feature › *RSAT: Active Directory Domain Services tools*.

**"This computer isn't joined to a domain"**
Repère needs Active Directory: open it on a computer in the domain.

**"WMI isn't answering"**
Repère can't tell whether the computer is joined to a domain. Restarting the *Windows Management Instrumentation* service (Winmgmt), or the computer, often fixes it.

**"Unknown launch option"**
The shortcut's target holds an option Repère doesn't know, or a list with spaces. Write `-Domains a.local,b.local`, with no space after the commas. The options are in [Administration](administration.md#launch-options).

**"Couldn't read the forest's domains"**
At the very first start, Repère doesn't have the list of the forest's domains yet, and Active Directory didn't give it within 10 seconds, or answered with an error; the window gives the reason. Connect to the network (or the VPN) and click **Try again**, or **Continue with** your own domain alone (the other domains appear if the forest answers later). **Quit** closes Repère. At later starts, Repère starts with the list read last time (`domaines.json`) and doesn't ask.

**Nothing opens after the double-click**
The first start after Windows starts can take about fifteen seconds; Repère's startup screen shows meanwhile. If it doesn't show, run Repère.cmd from a command prompt to see the message.

**The startup screen's bar doesn't move**
Windows's animations are turned off (Settings › Accessibility › Visual effects). Over Remote Desktop, Windows turns them off too unless the connection is fast: in Remote Desktop Connection, **Show Options › Experience**, choose **LAN (10 Mbps or higher)** or check **Menu and window animation**.

## Searching

**"No computers found"**
The message says where Repère searched. Try **Search all domains**, check the search type (**Name contains** or **Description contains**), or **Remove the advanced criteria** if **Advanced** is on.

**"Narrow the search to see them all"**
The search found more results than the limit. Add letters, or click **Show all**: the same search, without a limit, may take a while.

**"No answer from…" or "Search canceled"**
A domain or domain controller didn't answer in time. The other domains' results still show; search again with F5.

**A name from the list isn't found**
Names not found show above the results, with **Copy**. Search for them without a domain (`ORD-01`, not `DEMO\ORD-01$`), or in **All domains**.

## Acting on a computer

**"Off or unreachable"**
The computer doesn't answer ping: it's off, off the network, or a firewall blocks it. **Check online** tests it again.

**Specifications or Remote PowerShell: "WinRM"**
WinRM isn't on on the computer. Repère offers to turn it on for the operation, then puts it back as it was. For Specifications, **Read over DCOM** reads without WinRM, more slowly.

**"Access denied"**
Your account isn't allowed to do this on that computer or in that OU. Repère acts with your rights: ask your domain administrator for them.

**"another computer answered to this name: its address in the DNS is probably stale"**
Repère reached an address, but another computer answered there (Kerberos error 0x80090322): the name's DNS record points to another computer, for example because the address was given to someone else. Fix or delete the record in the DNS (cleaning up stale records, *scavenging*, keeps it from coming back), or reach the computer by its IP address.

**Take control doesn't work**
Take control needs settings in the domain: see [Administration](administration.md#take-control).

**No BitLocker key, or no LAPS password**
A notification says so. Either AD has none for this computer, or your account isn't allowed to read them. An encrypted Windows LAPS password also needs the right to decrypt it.

**"Left out"**
Repère never disables, deletes or moves a domain controller, or the computer it runs on. A computer protected from accidental deletion isn't moved.
For users, **Delete from AD…** leaves out the account Repère runs as, the domain's built-in accounts, trust accounts between domains and accounts protected from accidental deletion. See [Delete from AD](guide.md#delete-from-ad).

**Next name: "Couldn't check SCCM"**
The SCCM site isn't set, the Configuration Manager console is missing on this computer, or your account can't read SCCM. The reason is shown; **Settings › SCCM › Test** helps find which. The names offered then come from AD alone.

## DHCP

What the **DHCP** page and the **Network (DHCP)** card in Properties say. The rights and the tools: see [Administration](administration.md#dhcp). After a fix, read again with **Refresh all** (Ctrl+F5) on the page, or F5 in Properties for the card; otherwise Repère reads again by itself after 5 minutes (a list of servers that couldn't be read, or a server that failed the card). `tools\Test-DhcpRead.ps1` shows, server by server, what each answers: the error kinds and their codes.

**"DhcpServer module not found: install the RSAT DHCP Server tools."**
The DHCP page says it in place of the servers, and the Network (DHCP) card doesn't show. Install the RSAT DHCP Server tools (`Add-WindowsCapability -Online -Name Rsat.DHCP.Tools~~~~0.0.1.0`), then click **Refresh**.

**"the DhcpServer module won't load: …"**
The tools are there, but PowerShell couldn't load the module; the reason follows. Reinstall the RSAT DHCP Server tools, and try `Import-Module DhcpServer` in PowerShell 7 to see the whole error.

**"access denied (DHCP Users)"**
The server refuses your account the read. Ask to be a member of that server's *DHCP Users* group, then sign in to Windows again: a group you were added to counts only from the next session. If you're already a member, see [Administration](administration.md#dhcp). The page says it under the server's name, the card as *DHCP-03: access denied (DHCP Users)*.

**"the server isn't answering"**
Repère couldn't reach the server: it's off or off the network, its name isn't in DNS, or a firewall blocks RPC between your computer and it (TCP 135 and the dynamic RPC ports, as for the DHCP console; Repère doesn't use WinRM for DHCP). An address that doesn't answer takes about twenty seconds to fail. Check with `Get-DhcpServerv4Scope -ComputerName SERVER-NAME` from your computer, then click **Refresh all**; the other servers show anyway.

**"the DHCP Server service isn't running"**
The server answers, but its *DHCP Server* service is stopped: start it on that server, then click **Refresh all**.

**"error N: …"**
Another error, with its code and the server's first sentence. `tools\Test-DhcpRead.ps1` shows the whole error.

**"the server's answer couldn't be read"**
The server answered, but a value in its answer couldn't be read (a scope without a valid address, for example). `tools\Test-DhcpRead.ps1` shows which.

**"another computer answered to this name: its address in the DNS is probably stale"**
For a DHCP server, the DNS record of its name points to another computer. Fix it in DNS: see [Acting on a computer](#acting-on-a-computer).

**"no answer within 30 seconds" (or 60, or 120)**
A server is too slow: Repère set that read aside (30 seconds for the list of servers, 60 for a server, 120 for a scope; for the card, 10 seconds of DNS plus 30 per server added, hence *Not read: no answer within 70 seconds*). The other reads go on. Try again with **Refresh all** (Ctrl+F5); `tools\Test-DhcpRead.ps1` measures the times on your site.

**"No DHCP server is authorized in AD."**
The page finds no server to read: the list comes from AD, which authorizes none. Authorize the server in the DHCP console. As long as that's so, the Network (DHCP) card doesn't show.

**"… AD entries without a FQDN, never read" below the servers**
AD authorizes this server under an IP address or a short name (*dhcpold*) rather than its full DNS name: `netsh dhcp add server` and `Add-DhcpServerInDC` accept either. Repère never queries it, for the page or the card: querying it would send your credentials to whoever holds the address, or to the machine that answers to the short name on the network. **Show all** names them, with a short name's addresses in brackets. The same line is under the list in **Add or remove servers…**, where these servers can't be added. Most often it's the entry of a server retired long ago: remove it. Otherwise, authorize the server under its FQDN in the DHCP console (or `Add-DhcpServerInDC -DnsName dhcp-01.domain.local -IPAddress …`), remove the old entry (`Remove-DhcpServerInDC`), then click **Refresh all**. When no entry has a FQDN, the page says so instead of the servers, with a **Refresh** button: **"No DHCP server has a FQDN in AD: …"**.

**"No server added: add one on the left."**
Repère asks only the servers added, and there are none. Click **Add or remove servers…**; until one is added, the Network (DHCP) card doesn't appear in Properties.

**"Server list can't be read: …"**
AD didn't give the list of DHCP servers; the reason follows. Fix it, then click **Refresh**: otherwise Repère reads again after 5 minutes.

**"Scope can't be read: …"**
Reading this scope failed; the reason follows, one of those on this page. After a fix, **Refresh**, beside the scope's name (F5), reads it alone.

**"No scope can be read: the reason is on the left."**
No scope of the servers added could be read; the reason is under the server's name, in the list on the left, and it's one of those on this page.

**"No scope and no server added contains "…"."**
The search on the left finds only scopes and servers. For a computer or a MAC address, open its scope, then type in **Filter results**, on the right. If a scope is shown, the **Filter … for "…"** button, under the box, does it for you.

**"No scope on the servers added holds 10.0.9.20."**, under the search box
The address is in none of the scopes read. If it should be, add the server that has its scope (**Add or remove servers…**).

**"DHCP-03 couldn't be read."**
Said under the search box: that server couldn't be read, so the search doesn't know its scopes. Clear the search: the reason is under its name, on the left. A failover server whose partner answered isn't named: the partner gave its scopes.

**A line "DHCP-02: …" under two servers in failover**
One of the two answered and its scopes show; the line says why the other didn't, with one of the reasons on this page.

**The Network (DHCP) card: "No scope on the servers added holds …"**
The address is in no scope of the servers added, so nobody was asked: a static address, a VPN, or a server not added or not authorized in AD.

**The Network (DHCP) card: "No lease for … on the DHCP servers added"**
No server added has a lease for the address DNS gives the computer: the lease expired and was removed, the address is fixed, the server that gave it isn't added, or the address in DNS is out of date. Under the line, the servers that couldn't answer, with their reason: a lease may be there.

**The Network (DHCP) card: "No IPv4 address in DNS for …"**
DNS gives no IPv4 address for the computer's name, or doesn't answer: the reason, when there is one, follows the colon. A computer that's been off for a long time may have no record any more. **This computer has no DNS name**: the card has no name to ask DNS.

**The Network (DHCP) card: "DNS gives … for …: an old record?"**
The lease for this address is under another host name: the address was given to another computer, and this computer's DNS record is out of date. Fix it in DNS. **Name in DHCP** gives the lease's name.

**The Network (DHCP) card: "Address declined by a client: an address conflict?"**
The lease for this address is *Declined*: a client found the address already in use, often this computer with a fixed address. Look for who else has that address; DNS isn't the cause.

**The Network (DHCP) card: "Not read: …"**
The read failed; the reason follows, one of those on this page.

**The Network (DHCP) card isn't there**
It's left out on purpose when the DhcpServer module is missing, when no server is added on the DHCP page, or when AD authorizes no DHCP server or can't give the list. Open the **DHCP** page (Ctrl+4): it says which of these it is.

## Settings

**"parametres.json" can't be read**
The file was edited by hand and has a mistake. Repère keeps it as it is and uses the defaults. Fix it in `%APPDATA%\Repere`, or save a setting: the file is then set aside as `parametres.json.illisible`.

**"in use by another program, defaults used"**
A settings file in `%APPDATA%\Repere` is open in another program (a backup, an antivirus, a sync). Repère waits a moment, then uses the defaults for that file without overwriting it: what it would have saved isn't written while the file is in use. Wait for the program to finish, or exclude the folder from its scan, then start Repère again.

**Repère is in French (or English) and you want the other language**
**Settings › Appearance › Language**, or the `-Language en` or `-Language fr` launch option. After the change, **Restart Repère**, under the language, closes Repère and starts it again in the chosen language.

**Get the default window, themes or searches back**
Close Repère and delete the matching file in `%APPDATA%\Repere` (see [Administration](administration.md#where-repère-keeps-its-settings)).

## Anything else?

Open an issue in the [Issues](https://github.com/reperedev/Repere/issues), with the exact message and what you were doing.
