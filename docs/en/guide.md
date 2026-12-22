# Repère guide

*[Français](../fr/guide.md) · [Back to the README](../../README.en.md)*

- [The window](#the-window)
- [Computers](#computers)
  - [Searching](#searching)
  - [Acting on results](#acting-on-results)
  - [BitLocker keys](#bitlocker-keys)
  - [LAPS password](#laps-password)
  - [Specifications](#specifications)
  - [Take control](#take-control)
  - [Next name](#next-name)
- [Users](#users)
  - [Delete from AD](#delete-from-ad)
- [Groups](#groups)
- [DHCP](#dhcp)
  - [Servers and scopes](#servers-and-scopes)
  - [Leases and reservations](#leases-and-reservations)
  - [Finding a scope or a device](#finding-a-scope-or-a-device)
  - [What Repère reads, and when](#what-repère-reads-and-when)
  - [The Network (DHCP) card](#the-network-dhcp-card)
- [Settings](#settings)
- [Keyboard shortcuts](#keyboard-shortcuts)

The screenshots use Repère's sample AD, whose descriptions and names are in French.

## The window

The window has four pages: **Computers**, **Users**, **Groups** and [**DHCP**](#dhcp). The first three work the same way:

1. the **domain** to search, or **All domains**;
2. the **search type** (by name, by description…);
3. the **search box**, then Enter or **Search**.

Results show in a grid. Click a column to sort by it, and filter it (**Filters**); **Columns** picks which ones show, and **Export** saves the results shown as CSV: the columns shown, in their order, with the dates in full and each row's distinguished name last. The ↓ arrow in the search box brings back your **recent searches**.

A search that finds nothing says where it searched and suggests what to do next, such as **Search all domains**. What happens in the background (an action that finished, a computer that can't be reached) shows in a notification at the bottom of the window.

## Computers

### Searching

| Search type | To find |
|---|---|
| **Name contains** | computers whose name contains these letters: `ORD`, `ORD-01`. |
| **Description contains**, **starts with**, **ends with** | by the description in AD: `reception`, `Julie Bertrand`. |
| **No description** | the computers to describe. |
| **IP address** | the computer that has this address in DNS: `10.0.1.14`. |
| **List of names** | several computers at once: paste a list from a ticket or from Excel. Names not found show above the results, ready to copy. |
| **BitLocker key ID** | the computer whose BitLocker recovery screen shows this ID (at least the first 8 characters). |

**Advanced** adds criteria: the location (one OU, or OUs with a given name), the account's status, the OS and how long ago it last logged on.

![Advanced search: disabled computers in the Communs OUs, logged on less than 2 weeks ago](images/avancee.png)

The **Online** column says whether the computer answers, with its IP address: a search that finds a single computer checks it on its own, and **Check online** does it for the selection. The **Account** column says whether the account is enabled in AD.

In orange: a Windows whose support has ended, and a computer with no logon for 90 days or more, or that never logged on. The tooltip says why: the end of support date for this version or this edition, "probably unused" or "never logged on".

Double-click a computer (or press Alt+Enter) to open its **Properties**: what AD knows about it, even when it's off. **Specifications…**, in its **OS** card, reads the computer itself.

### Acting on results

Select one or more computers, then right-click (or use the bar above the results). The actions are grouped in four menus:

- **Active Directory**: edit the description, move to an OU, see the groups or add and remove several computers at once, enable or disable, delete from AD.
- **Keys and passwords**: BitLocker keys and LAPS password.
- **Remote tools**: Remote Desktop, take control, signed-in users, specifications, and the usual consoles (Computer Management, C$, Remote PowerShell, Services, Event Viewer, force policy update).
- **Restart**: restart with a message to the person, or cancel a planned restart.

The **Copy** submenu copies the name, the names on one line (separated by commas) or the rows, with the columns Export saves.

**Quick access**, at the top of the menu, keeps the actions you use most one click away: to begin with **Properties…**, **Specifications…**, **Remote Desktop** and **Copy name**. To add an action, right-click it in its submenu (or press Shift+F10, or the Menu key, when it has the focus), then **Pin to Quick access**; to remove one, do the same on the pinned action, then **Unpin from Quick access**. Drag a pinned action to change its place, or use Alt+↑ and Alt+↓. The submenus keep every action. Your list is kept from one time to the next; unpin every action and the section goes away.

![The right-click menu, with Quick access at the top and the remote tools](images/menu.png)

### BitLocker keys

The recovery keys of each disk, newest first. Old ones, left behind by a reinstall or a replaced disk, can be checked in one click (**Select old keys**) and deleted.

![The BitLocker keys of a computer with two disks, one of them old](images/bitlocker.png)

To find the computer from the blue recovery screen, search by **BitLocker key ID**.

### LAPS password

The local administrator's password, from Windows LAPS or legacy LAPS, for one or more computers. It stays hidden until you show it, and is neither saved nor logged.

![The LAPS password of two computers](images/laps.png)

### Specifications

A computer's hardware, Windows, network, monitors, battery, docking station and installed programs, with what needs attention: a nearly full disk, a worn battery, a computer that hasn't restarted in a long time. **Specifications…** opens it, from the right-click menu, the action bar or the **OS** card of the computer's **Properties**.

![A laptop's specifications: its alerts, its folded sections and its three monitors](images/caracteristiques.png)

- **Copy** (Ctrl+C) gives the report as text, to paste into a ticket; **Export** saves it as JSON and text in `Documents\PCSpecs`; **Refresh** (F5) reads the computer again.
- Each section folds; **Collapse all** keeps only their summary.
- The window opens once the computer has been reached. If it's off, Repère says so within a few seconds. Without WinRM, Repère offers to turn it on for the reading (it's put back as it was when the window closes), or to **Read over DCOM**, which is slower.
- With a site in **Settings › SCCM**, a computer that's off, not in DNS or too slow opens on its last SCCM inventory, under a banner that gives its date: amber after two missed inventories, red after four. Reached but unreadable (access denied), Repère offers **Read from SCCM**; without WinRM too, beside **Enable WinRM** and **Read over DCOM**, to see its inventory without reaching the computer. The values are those of the inventory's day: the user becomes **Last user**, and monitors, battery and docking station aren't in it. **Refresh** (F5) tries the computer first, then SCCM if it isn't reached, or if SCCM was chosen or shown since the window last read the computer; reached but unreadable, the computer shows its error. An undated inventory is red. If SCCM doesn't have the computer either, has no inventory of it (it found it but never inventoried it) or couldn't be read, the notification says so, or the window after **Read from SCCM** or **Refresh**.

### Take control

**Remote Desktop** opens a *new* session: the person at the computer loses their screen. **Take control…** joins *their* session instead, to watch or take control, with their consent. **Signed-in users…** only says who has a session open, without joining it.

![Taking control of a computer with two open sessions](images/prendre-la-main.png)

Take control needs a few settings in the domain: see [Administration](administration.md#take-control).

### Next name

**Next name**, in the action bar (or Ctrl+N), finds the next free name in a series, in AD and, if you want, in SCCM. Right-clicking a computer, **Next name in this series…**, opens it right on its series: `ORD-0143` gives `ORD-####`. The button does the same with a computer selected.

![The next names of the ORD-## series](images/prochain-nom.png)

No syntax to learn:

- type the start of a name and click a series already in AD (`ORD-## · 13`);
- or type a real name, `ORD-0143`, which becomes `ORD-####`.

Repère shows the name in blocks: click a block to fix it or make it vary. To write a pattern yourself, `#` is a digit and `@` a letter: `ORD-@@@-####` gives `ORD-AAA-0001`, then `ORD-AAB-0001` after `ORD-AAA-9999`. **Options** picks a random order, fills gaps, starts at a given name or avoids characters (`IO0`).

Good to know:

- a disabled computer counts as taken;
- **Search** (or Enter) reads AD and asks SCCM again, for a computer added since;
- the name is **not reserved**: someone else can take it in the meantime.

With SCCM, Repère asks only about the names it's about to offer: a name SCCM has is skipped, without changing where the series goes on from. If AD ends at `ORD-0100` and SCCM has `ORD-0101` and `ORD-0150`, the next name is `ORD-0102`. Each name is **In SCCM**, **Free in SCCM (with your access)**, or Repère **couldn't check SCCM**, with the reason. SCCM may show your account only some of the computers: a name it hides looks free. It needs the site in **Settings › SCCM**, the Configuration Manager console on this computer, and read access to SCCM.

## Users

Type the start of the first name, last name, logon name or email: `bert` finds Julie and Jean Bertrand, `julie b` only Julie. **Locked out** and **Disabled** list all such accounts, and a list of logon names or emails finds them all at once.

![The Bertrands of two domains](images/utilisateurs.png)

- **Unlock**, without touching the password.
- **New password…**: a generated password that's easy to dictate (`Apple-Cloud-Rabbit-47`), the default one from **Settings**, or another. It shows once and is saved nowhere. For a locked-out account, **Also unlock the account** (ticked) unlocks it once the password is set.
- **Disable…** and **Enable**.
- **Delete from AD…**, after a confirmation that says what each account takes with it or leaves behind: see [below](#delete-from-ad).
- **Properties…**: since when the account is locked out and why, when the account and the password expire, and its groups, direct or inherited, to add or remove.
- **Add to a group…** and **Remove from a group…**: several accounts at once. **Compare groups…** puts two users' groups side by side.
- **User's computers**: the computers whose description holds their name.

![New password for Luc Lefebvre](images/reinitialiser.png)

![The properties of Marc Durand, locked out after 5 bad passwords](images/proprietes.png)

### Delete from AD

**Delete from AD…** deletes one or more users: from the right-click menu (after **Disable…**), with the trash button at the end of the action bar, or with Del in the grid. **Properties…** has the same button, in its **Account** card.

Repère first reads each account, in the background, on the domain controller it will be deleted on (the domain's PDC, as for the other user changes); the window stays usable. The decision is yours: what needs attention is flagged, never refused. Repère only refuses these accounts, named under **Left out**:

- the account Repère runs as;
- the domain's built-in accounts (RID under 1000, `krbtgt` and a read-only domain controller's `krbtgt_<n>`);
- trust accounts between domains;
- accounts protected from accidental deletion: Repère says so, and never removes the protection.

The confirmation first says whether the forest can give a deleted account back. It reads the forest's AD Recycle Bin (the *Recycle Bin Feature*'s `EnabledScopes` holds `CN=Partitions`):

- AD Recycle Bin enabled: a domain admin can restore it for N days (`msDS-deletedObjectLifetime`, else `tombstoneLifetime`, else 60), with its groups and attributes;
- disabled: they can restore it only without its groups, its manager or most of its attributes;
- unreadable: it says Repère couldn't tell.

With several accounts, it counts what to check ("To check: 2 still enabled, 1 with a mailbox…"). It also says where each account's record will be saved. Its details give, for each account, starting with those that have something to weigh:

- its name, logon name, domain and OU;
- still enabled (⚠), with its last logon, or disabled, and since when: when its state last changed, from replication metadata. The last logon comes from `lastLogonTimestamp`, which can be up to 14 days behind;
- expired, with its last day: the day before its `AccountExpirationDate`, as in **Properties**;
- member of a protected (privileged) group, nested ones included (⚠), or `adminCount = 1`, which says it once was (⚠);
- an Exchange mailbox, which the deletion disconnects (⚠), or one in Exchange Online (⚠);
- synced with Entra ID: the cloud account will be deleted at the next sync (⚠);
- its direct reports, who lose their manager (⚠);
- the objects it holds, deleted with it (`ExchangeActiveSyncDevices`, for example);
- its home folder and profile path, which stay behind;
- how many groups it's in.

**Cancel** is the default button. Past 25 accounts, you type their number to confirm, as for computers.

Just before deleting each account, Repère saves its record as JSON in `%APPDATA%\Repere\Suppressions`, one file per account (`2026-12-02_143005_srey_demo.local.json`): its DN, objectGUID, SID, logon name and UPN, display name, first and last name, email, title, department, company, office, description, employee ID, office and mobile phones, email addresses (`proxyAddresses`), manager and direct reports, groups (`memberOf`) and primary group, home folder and drive, profile path, logon script, whether it was enabled, when it was created and when it expires; and when, by whom and on which domain controller it was deleted. Nothing secret. It isn't an audit log: it's what you need to recreate the account, or to put back what a restore without the AD Recycle Bin loses. If the record can't be saved, the account isn't deleted; if AD refuses the deletion, the record is removed.

A record holds personal data, so Repère keeps it for a year. Each time it deletes users, it deletes the records over a year old from that folder, going by the date in their name, and touches no other file. To keep one longer, copy it somewhere else.

To delete, Repère reads the account again on that domain controller, and refuses it again if it's one it leaves out. If AD refuses the deletion because the account holds objects (ActiveSync devices…), Repère deletes those objects, with everything under them, then the account. It then looks for it on that domain controller: a row only leaves the grid once the account can't be found there; if the domain controller can't confirm it, the report says so (⚠) and the row stays. The report gives ✔, ✖ or ⚠ for each account, and the open **Properties** of deleted accounts close.

Repère doesn't restore accounts: with the AD Recycle Bin, `Restore-ADObject` or the Active Directory Administrative Center (**Deleted Objects**) brings one back, and by default only a domain admin can see it there and restore it. The rights deleting and restoring need: see [Administration](administration.md#deleting-users).

## Groups

Search by name or description, or find the groups with **No members**. **Properties…** lists the members, from the whole forest, and the groups this group belongs to; you can add and remove members there, and open a member with one click.

![The properties of GG-Accueil](images/groupes.png)

## DHCP

The **DHCP** page (Ctrl+4) says which computer has an IP address, and how full a scope is. It reads the DHCP servers and changes nothing on them.

![The DHCP page: the servers added and their scopes on the left, the leases of the scope Postes on the right](images/dhcp.png)

To start:

1. **Add or remove servers…**, on the left, and check the ones you want to read.
2. Click a scope to see its leases. The search box finds it by its name, its server or an IP address.

You need the RSAT DHCP Server tools on your computer, and the right to read each server: see [Administration](administration.md#dhcp).

### Servers and scopes

Repère asks only the servers added: a site with many isn't read all at once. Your servers are kept from one session to the next.

- **Add or remove servers…** lists those AD authorizes: check to add, uncheck to remove, then **Apply**. When AD authorizes only one or two, they're all read, with nothing to choose.
- Click a server to collapse its scopes, and again to expand them. Repère remembers it. A collapsed server is still read: to stop that, remove it.
- Two servers in failover are one entry (**DHCP-01 ⇄ DHCP-02**) once either has been read.
- A server that doesn't answer says why under its name: see [Troubleshooting](troubleshooting.md#dhcp).
- **… AD entries without a FQDN, never read**, below the servers: AD authorizes these servers under an IP address or a short name. Repère doesn't ask them. **Show all** names them, and [Troubleshooting](troubleshooting.md#dhcp) says how to fix them.

Under each server, its IPv4 scopes, with the percentage of addresses in use. The bar turns red from 90%, and a scope that's turned off is marked **inactive**. DHCPv6 and multicast scopes aren't shown. As the list scrolls, the server whose scopes you're going through stays at the top. A search also shows the scopes of collapsed servers.

Drag the right edge of the list to widen or narrow it; a double-click gives it its first width back. Repère keeps the width you choose.

### Leases and reservations

The chosen scope shows its range, its lease duration and its addresses in use and free (**16 of 200 in use**, **184 free**), with a bar that turns red from 90%. Leases, reservations and declined addresses count as in use. When its failover isn't normal, the line under its name says so (**failover: partner down**, for example); that state is read with the server, so **Refresh all** reads it again. **Leases** and **Reservations** switch the list.

| Column | What it says |
|---|---|
| **Status** | A lease is **Active**, **Reserved**, **Expired**, **Declined** (a device found the address already in use) or **Offered**. A reservation is **In use** or **Free**. |
| **Name** | The name the device gave itself |
| **IP address**, **MAC address** | |
| **Expires** | When the lease ends |

**Columns** adds **Host name**, **Description**, **Server** and **Scope**.

On a row:

- **Open computer**, or a double-click, looks up the computer of that name in AD and opens its **Properties**. If AD has none, the bar at the bottom says so. A lease with no usable name (none, or a declined address's **BAD_ADDRESS**) has no computer to open.
- Right-click also offers **Copy**: the IP address (Ctrl+C), the MAC address, the name or the rows (Ctrl+Shift+C).

Repère looks the computer up by the lease's host name (in the DHCP server's domain first) and by its account: a computer renamed in AD only is found.

> **The name isn't proof of a device's identity.** It's the one the device gave itself, and a device can borrow another computer's name.

**Filter results** keeps the rows that contain a text, and **Filters** filters a column. **Export** saves the rows shown as CSV. An export lists each device's MAC address and name: keep it where only your team can read it.

### Finding a scope or a device

The box at the top left (Ctrl+F) looks for a scope or a server among those added, not in the leases. The list keeps only what's found; Esc brings it back whole.

| You type | Repère shows |
|---|---|
| a full IP address, `10.0.1.14` | the scope that holds it, with its leases |
| a scope's name or the start of an address, `Wi-Fi` or `10.0.1` | the scopes found; Enter opens the first |
| a server, `DHCP-01` | all its scopes |

To find a device, open its scope, then type its name, its IP address or its MAC address (with or without separators) in **Filter results**, on the right. A full IP address keeps only that address. If you typed it on the left and nothing is found, the button under the box (**Filter Postes for "ORD-01"**) looks for it in the scope shown. If you don't know a computer's scope, the [Network (DHCP) card](#the-network-dhcp-card) in its **Properties** shows its lease.

### What Repère reads, and when

Nothing is read in the background or at regular intervals.

- **When the page opens**: the servers added and their scopes.
- **When you choose a scope**, or search for a full IP address: that scope's leases and reservations. How many there are shows only once the scope is read.
- **With Refresh** (F5), beside the scope's name: the leases, reservations and addresses in use of the scope shown. The rows and the selection stay in place while it's read. With no scope shown, F5 reads everything.
- **With Refresh all** (Ctrl+F5), at the bottom left: the list of servers, the servers added and the scopes already read.

Until then, Repère keeps what it read. **Expires** and "read 5 min ago" move with the time without reading anything; the tooltip of "read" gives the date and time of the read. A filter on **Expires** moves too: a lease ticked under "in 14 h" leaves it once it says "in 13 h".

### The Network (DHCP) card

A computer's **Properties** have a **Network (DHCP)** card, after **Connection**: that computer's lease.

![The Network (DHCP) card in ORD-01's Properties](images/dhcp-carte.png)

Repère takes the IPv4 address DNS gives for the computer's DNS name (the first, if there are several), looks for it in the servers added (not asking those whose known scopes can't hold it) and stops at the first lease found. **Show in DHCP** opens the DHCP page on that lease: the scope that holds the address, filtered on it.

If the lease's host name isn't the computer's, the card adds **Name in DHCP** with *DNS gives … for …: an old record?*: the address in DNS probably belongs to another computer now.

The card is read when the **Properties** open and when you read them again (F5). Without DHCP, no window shows a failure: the card isn't there when

- the RSAT DHCP Server tools are missing;
- no server is added on the DHCP page;
- AD authorizes no DHCP server, or can't give the list.

A list of servers that couldn't be read is read again after 5 minutes, and a server that failed isn't asked again by the next Properties for 5 minutes, unless by F5 or by **Refresh all** on the DHCP page. The card's messages: see [Troubleshooting](troubleshooting.md#dhcp).

## Settings

The **Settings** button, at the top right, has these pages:

- **Appearance**: light or dark mode, themes (or your own, with the editor), font, text size, density, and the language, French or English. After a language change, **Restart Repère** closes Repère and starts it again in the chosen language.
- **Move to**: the OUs offered to move a computer to.
- **Restart**: the delay and message **Restart…** suggests.
- **Passwords**: a generated password, of 2 to 6 words (3 by default; at least 14 characters, so the domain accepts it), or always the same temporary password, kept encrypted for your Windows account.
- **SCCM**: the site code and server **Next name…** checks and **Specifications** reads the inventory from, how often the site inventories computers (7 days by default), and **Test**, which says whether the site answers, through which server, and whether this computer's inventory can be read.
- **Shortcuts**: the list of keyboard shortcuts.

Everything saves without a button: when you leave a box, change pages or close the window.

Under the version number, **What's new** shows what the version brought. That window also opens by itself the first time a new version starts.

![The mode and the themes](images/apparence.png)

## Keyboard shortcuts

| Where | Keys | To |
|---|---|---|
| Main window | Ctrl+1, Ctrl+2, Ctrl+3, Ctrl+4 | Computers, Users, Groups, DHCP |
| | Ctrl+F | Go to the search box |
| | Enter | Search |
| | F5 | Search again |
| | Esc | Stop the search |
| | Ctrl+N | Next name… (Computers page) |
| | ↓ (search box) | Recent searches |
| Results | ↓ ↑ | Go through the results |
| | Ctrl+A | Select all |
| | Ctrl+C | Copy the selected names (logon names on Users), or the selected text |
| | Ctrl+Shift+C | Copy the selected rows |
| | Drag over text | Select that text, to copy part of it |
| | Right-click or Shift+F10 | All actions |
| | Double-click | Properties… |
| | Alt+↑, Alt+↓ | Move a Quick access action, at the top of the right-click menu (Computers page) |
| Computers | F2 | Edit description… |
| | Del | Delete from AD… (with confirmation) |
| | Alt+Enter | Properties… |
| Specifications | F5 | Read again |
| | Ctrl+C | Copy the report |
| | Esc | Stop reading, then close the window |
| Users | Del | Delete from AD… (with confirmation) |
| DHCP | Ctrl+F | Go to the search box |
| | Enter (search box) | Open the first scope found |
| | ↓ ↑ (list of servers) | Go through the servers and the scopes; Enter opens the scope, or collapses the server |
| | ← → (edge of the list) | Change the width of the list |
| | Ctrl+C | Copy the selected IP addresses |
| | F5 | Read the scope shown again |
| | Ctrl+F5 | Refresh all |
| | Esc | Clear the search, then the filter (the filter first, in its own box) |
| Properties | F5 | Read again |
| | Esc | Cancel the edit in progress, then close the window |
