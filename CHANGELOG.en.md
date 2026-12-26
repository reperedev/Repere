# Changelog

Versions before 0.15.1 are described in French only, in [CHANGELOG.md](CHANGELOG.md).

## 0.17.0 — coming soon

### DHCP
- **A DHCP page (Ctrl+4) says which computer has an IP address, and how full a scope is**: the DHCP servers authorized in AD, their scopes with how much of each is used, and the leases and reservations of the chosen scope.
  - You add the servers to read (**Add or remove servers…**): a site with many isn't read all at once, and a server not added is never asked. When AD authorizes only one or two, they're all read. Two servers in failover are one entry. The choice is kept in `parametres.json`.
  - A scope says how many of its addresses are in use and free, with a bar that turns red from 90%, the state of its failover when it isn't normal, and its description.
  - Selecting a lease or a reservation shows the gateway and DNS servers its scope gives devices.
  - Drag the right edge of the server list to widen it; it keeps its width from one session to the next.
  - The servers AD authorizes under an IP address or a short name are counted under the list of servers and under the one in **Add or remove servers…** (**Show all** names them): Repère never asks them. Troubleshooting says how to authorize them under their FQDN.
  - Click a server to collapse its scopes; Repère remembers it.
  - As the server list scrolls, the server whose scopes you're going through stays at the top.
  - **Open computer**, or a double-click, looks up the computer of that name in AD and opens its **Properties**. **Copy**, **Export**, **Columns**, **Filters** and **Filter results** work as on the other pages.
- **A full IP address says which device has it**: the answer shows above the scope (the device, its MAC address, when the lease ends), and its row is selected among the others.
  - Without a lease, it says whether the address is reserved, declined by a device, or outside the scope's range. "No lease" doesn't mean "free": a device set up with a static address isn't in DHCP.
  - The answer doesn't wait for a large scope to be read, and a reading over a minute old is checked with the server again.
- **A search finds a scope by its name or its server**: in the scope, **Filter results** finds a lease by its name, its IP address or its MAC address (with or without separators).
  - When the search finds nothing, a button looks for the text in the scope shown.
  - The time a scope took to read follows the count of leases, as a search's does on the other pages; its tooltip says when the server answered.
- **The Addresses view helps find a free address**: every address of the scope as a square, by what it is (lease, reservation, excluded, free…), with **First free address** then **Next free address**.
  - **Free** means no lease and no reservation: a device with a static address may be using it. Check with a ping, then the ARP table, before you use it.
  - An address you search for is chosen there too; the arrows go from square to square and Ctrl+C copies the address.
  - A scope larger than a /22 first shows a tile per /24.
- **A computer's Properties have a Network (DHCP) card**: its lease (server, scope, expiry, reservation), found by the address DNS gives its name. It's read only when you click **Read the lease**: opening **Properties** asks the DHCP servers nothing. **Show in DHCP** searches for that address on the page; if the lease is under another name, the card says so: the DNS record is probably old.
- **Repère only reads, and only when you ask**: nothing in the background or at regular intervals, and what was read is kept until you read it again, with **Refresh** (F5) for the scope shown or **Refresh all** (Ctrl+F5) for every server added. **Expires** and "read 5 min ago" move with the time without reading anything.
  - Up to eight servers are read at the same time, one reading at a time for each: a server that doesn't answer doesn't block the others.
- **You need the RSAT DHCP Server tools on the computer Repère runs on, and to be a member of the DHCP Users group on each server to read.** Without the tools, the page says so and the card doesn't show. `tools\Test-DhcpRead.ps1` checks the read on site without printing anything about the servers, and the guide, the administration page and the troubleshooting page say the rest.

### Computers, Users and Groups
- **Cancelling a read can no longer close Repère**: very rarely, a read stopped just as it was ending closed it without a message.
- **A new search keeps the sort you chose in Users and Groups**: the click on a column header was forgotten as soon as the list changed.
- **Copy rows is about five times faster** on a large selection, and exporting a long list is faster too.
- **Closing Properties no longer reads the window it was opened from again for nothing**: only when a change was started there.
- **Enable asks for confirmation for several accounts**: above 25, Enable, Disable and removing members from a group ask you to type how many.
- **Closing Repère during a change in AD asks first**: it could stop partway, with no report.
- **The same change can't be started twice at once**: if the domain controller stops answering, only the uncertain lines are left to check.
- **The report of a change shows every line, with Copy**: it stopped at 15, and a login with a space hid the reason. A long list of failures scrolls.
- **Copy says "Couldn't copy" when another program is using the clipboard**: Repère said "Copied" with nothing copied.
- **A setting that couldn't be saved is reported**: some were announced as saved.
- **Add members and the other group changes no longer freeze the window**: and the confirmation for a privileged group is asked even when Repère couldn't check it.
- **A deletion that fails partway says what is already gone**: the number of child objects, BitLocker keys included. The user's record is then kept.
- **Screen readers name the rows, the cells and the buttons**: the tabs change the page there too.
- **A value that starts with a line break is protected in copies and exports**: like those Excel would take for a formula.

### Computers
- **Signed-in users… shows the sessions as a table**: one row per user, with their state, session, idle time and logon time, easier to read when there are many. Every selected computer is there, instead of the first 15.
- **Signed-in users… no longer waits for the slowest computer**: the window opens within two seconds and fills in as the answers come. A computer that's switched off no longer delays the others.
- **Take control… says a session's state in Repère's language**: "Active" or "Disconnected", instead of Windows' abbreviation ("Déco", "Disc").
- **Specifications shows faster**: Repère only asks Windows for the values it shows, reads the slow parts at the same time as the others, and keeps its check's connection instead of connecting again.
  - The programs' filter waits for a pause in the typing.
- **Specifications' list of programs is bigger**: it follows the window's height, instead of always showing nine. At the list's end, the mouse wheel scrolls the page.
- **A computer's Properties show faster and ask less of AD**: Repère groups its queries, and doesn't read the groups again after another field changes.
  - When nothing has changed, Refresh leaves the ticked groups, the filter and the scroll where they were.
- **A computer's Properties count its BitLocker keys again after a deletion**: they kept the old count until the next reading.
- **A change with no answer in time is no longer announced as done**: Properties said "Disabled." when the domain controller hadn't answered.
- **Delete from AD… says whether the AD Recycle Bin is on**: as for a user.
- **IP address no longer takes a slow DNS for a domain controller that doesn't answer**: the search stops after 60 seconds and says when the list is incomplete.
- **Next name… answers faster when thousands of names are taken**: the names read are no longer gone through at each change of the format.
- **Export is about twice as fast** with thousands of computers.
- **Groups… shows a group just added right away**: it's read where the change is made.
- **Turning WinRM on again pushes back the time it's put back as it was**: a terminal opened near the end could lose it.

### Users
- **The records of the users deleted from AD are no longer kept without limit**: they hold personal data, and Repère deletes those over a year old each time it deletes users.
- **Deleting a member of DnsAdmins flags it as privileged**: like the other administration groups.
- **A password that was reset no longer keeps the old expiry date**: neither when sorting nor in Export.

### Documentation
- **The guide is rewritten around what you want to do**: a page per subject, numbered pictures, a list of tips, and troubleshooting by exact message. The administration page and a reference page keep the details.

## 0.16.1 — 2026-12-07

### Users
- **Users can be deleted from AD**: **Delete from AD…**, from the right-click menu, the action bar, Del or **Properties**, for one or more accounts. The confirmation says whether the forest can give a deleted account back (AD Recycle Bin), and what each one takes with it or leaves behind: still enabled, protected groups, mailbox, Entra ID, direct reports, home folder. **Cancel** is the default button.
  - Repère leaves out the account it runs as, built-in accounts, trusts between domains and accounts protected from accidental deletion; the rest is your call.
- **Before each deletion, Repère saves the account's record** (SID, groups, manager, folders…) as JSON in `%APPDATA%\Repere\Suppressions`, to recreate it or put back what a restore without the AD Recycle Bin loses. Without a record, the account isn't deleted.
- **You choose how many words a generated password has**, in **Settings › Passwords**: 2 to 6, 3 by default, drawn from lists of about 200 words that are easy to dictate (Apple-Cloud-Rabbit-47).
  - Words that are hard to dictate are gone, such as one that sounds like another. Never under 14 characters, so the domain accepts it.
- **New password… says why "Must change it at next logon" is forced** for a generated or default password.
- **A search that finds one account selects it**, and **Unlock** becomes the primary button when that account is locked out (**Properties…** stays primary otherwise).
- **A user's Properties keep a comfortable width in a maximized window**, and the **Manager** is a link that opens their Properties.

### Security
- **Delete from AD… no longer shows BitLocker recovery passwords**: the confirmation gives the number of keys, their IDs and dates, and **Copy keys** reads the passwords only on request.
- **BitLocker keys hides the recovery passwords** until you click the eye, as **LAPS password** does, and Narrator no longer reads them in each key's name.
- **New password… recognizes smart card accounts**: it warns that a known password still gives network access, and **Reset** waits for a ticked box.
- **Remote PowerShell only trusts its own tasks to know how WinRM was**: a task created under a Repère name by a user of the computer could have WinRM stopped and disabled when Repère put it back.
- **Restart… warns for a domain controller, a server or the computer Repère runs on**, without preventing the restart.
- **Disable…, New password… and Remove from a group… say what makes an account sensitive**: adminCount = 1, the built-in Administrator, krbtgt (resetting it invalidates the domain's Kerberos tickets and is done twice), and, when you remove your own account from a privileged group, that you may not be able to put it back. Nothing is refused: the confirmation carries the facts.

### Computers
- **Quick access, at the top of the right-click menu, keeps your actions one click away**: to begin with **Properties…**, **Specifications…**, **Remote Desktop** and **Copy name**. The submenus keep every action.
  - To pin or unpin an action, right-click it, in its submenu or in Quick access (or Shift+F10, or the Menu key): the menu stays open.
  - To change its place, drag it, or use Alt+↑ and Alt+↓.
  - Each user has their own list, kept in `accesrapide.json`.
- **Double-clicking a computer opens its Properties**: as Alt+Enter does, and as for a user or a group. **Specifications…** is in its **OS** card, and opens that computer's, even if another one is selected in the grid.
- **Values in orange say why in their tooltip**, in the grid as in **Properties**:
  - **OS**: the end of support date for this version or this edition of Windows;
  - **Last logon**: "probably unused" after 90 days without a logon, or "never logged on";
  - **Account password**, in **Properties**: unchanged for 60 days, the computer probably hasn't contacted the domain since.
- **Windows 11 26H2 and 26H1 are recognized**: the **OS** column, **Properties** and Specifications name them and say when their support ends, instead of only their build.
- **Specifications now opens faster**: Repère no longer pings before each read (only to explain a failure), goes straight through the connection the check settled on (WinRM, DCOM, or **Read over DCOM**), and no longer reads the computer and its system twice.
- **Specifications sets virtual network adapters apart**: the addresses of virtual adapters (Hyper-V vEthernet, VPN, WSL, VirtualBox or VMware host-only, loopback) are under "Virtual adapters", muted. The main address, on top, is that of the adapter with the default gateway.
- **Each alert in Specifications leads to its section**: "Go to …" (click, or Tab then Enter) opens the section if it's collapsed and brings it into view.
- **Repère points out a stale DNS record**: when another computer answers to the name (Kerberos error 0x80090322), Specifications and the remote actions say so, instead of a computer that's off or a firewall.

### Computers, Users and Groups
- **In Windows high contrast, Repère uses Windows' colors**, whatever the theme chosen, and follows a change of contrast while Repère is open.
- **Screen readers announce the search and filter boxes by their hint** (e.g. "Description (e.g. reception)"), instead of as an unnamed box.

### Settings
- **A button restarts Repère after a language change**: **Restart Repère**, under the language, closes Repère (settings saved, WinRM put back) and starts it again in the language chosen, with the same launch options.

### Fixes

#### Users
- **Save no longer writes back to AD a value changed meanwhile**: only the values changed in the card are sent. A value changed on both sides isn't overwritten: the card shows it in red with AD's, and **Save** again writes yours.
- **An expired account no longer shows "Active"**: the **Status** column says "Expired", in red, and **New password…** warns when the account is expired or disabled, since the new password alone won't let them sign in.
- **Lockout takes fine-grained password policies into account**: when one applies to the account, the card names it and counts bad passwords against its threshold, duration and window. If it can't be read, it's named without a threshold.
- **A long password goes on to a second line** in **Password reset**, instead of pushing **Copy** out of the window.

#### Groups
- **Another domain's domain local groups, reached through nesting (AGDLP), are listed as inherited** in **Groups**, **Properties** and **Compare groups**.
- **A domain that doesn't answer is no longer asked again for 3 minutes by group reads**: they don't wait for it and say until when.
- **Compare groups reads each user on their domain's primary DC**: a group just added shows.
- **Add members… no longer offers the group's members**, and an account already in it counts as added instead of a failure.
- **A group's Properties keep the member search under way** when they're read again.
- **A group of exactly 200 members no longer shows as cut**.

#### Computers
- **Specifications recognizes access denied in every Windows language** by its error code, and then offers **Read from SCCM** as on a French or English Windows.
- **Specifications no longer says the build twice**: "10.0.26200" instead of "10.0.26200 (build 26200)".
- **A slow read of one computer no longer holds up another's**: LAPS password, BitLocker keys, groups.
- **LAPS password and BitLocker keys opened from Properties show even if that window was closed while they were read**, instead of being lost without a word.
- **Take control works on Windows in any language** (German, Italian, Dutch…), and with a logon name that contains a space.
- **Specifications stops when the connection to the computer is lost during the read**: the remaining sections no longer each wait out their timeout, and the window says so.
- **WinRM is put back when turning it on doesn't answer in time**: it could stay on for up to 4 hours while Repère said it wasn't. The report says it may have been turned on, and that it was put back, or when the computer will do it.
- **Closing Repère puts WinRM back** where only its windows used it (Specifications), within a few seconds at most. A terminal still open keeps it; the computer puts it back on its own after 4 hours or when it starts.
- **A terminal or Specifications reopened while WinRM is being put back waits for it to finish** instead of being cut: Remote PowerShell then carries on and offers to turn WinRM on again.
- **A description edited before a move is no longer lost** by the search under way.
- **List of names keeps a pasted IP address whole**, instead of turning it into "10".
- **Advanced search reads the OUs again at each search**: a new or renamed OU is found by **Name starts with** without restarting Repère.
- **Advanced search asks AD only for the computers shown when several OUs match Name starts with**: the OUs found share the limit instead of each asking for that many (12 OUs of 1,500 computers sent 18,000 to show 2,000).
- **Move to… reads the OUs again each time it opens**: an OU created while Repère is open is offered without restarting it. The tree shows at once from the last read, and changes only if the OUs did, keeping the OU chosen, the opened branches and the filter.
- **A domain that doesn't answer is no longer waited on forever** by **Move to…**, **Search in an OU** and **Settings › Move to**: after a minute, the tree says so. Closing the window or choosing another domain stops the read.
- **The OU filter waits for a short pause in typing** instead of going through the whole tree at each key.

#### Computers, Users and Groups
- **Repère no longer hangs at startup when the domain controller is slow to give the forest's domains**: it starts on the list read last time and updates it as soon as the forest answers, with a message when a domain is added or gone. On the very first start, with no answer after 10 seconds or an error, a window says so and offers **Try again**, **Continue with** the user's domain or **Quit**.
- **Clearer wording, in French and in English**: "List:" is capitalized in the recent searches; the limit message no longer repeats **Show all** ("narrow the search to see them all"); copying a BitLocker key says recovery password; logins are called logon names everywhere ("List of logon names").
- **Esc or a new search during a change no longer brings back the rows from before it**: a disabled computer no longer shows as enabled, nor an unlocked account as still locked.
- **When the filters hide every row, the grid says so**, instead of "No … found" (Users, Groups).
- **The filter on Properties lists only searches the name and detail**: "dc", "name" or the domain name kept every row (a user's or computer's **Groups**, a group's **Member of**).
- **Remove from a group… says why when the groups can't be read**.
- **When a background read's result can't be shown, a notification says so**, instead of nothing.
- **The busy pointer no longer goes away** when one task ends while another is still running.
- **Searches, reads and changes no longer wait on each other** in a single-domain forest.
- **Properties and Specifications have Repère's icon in the taskbar**, and a pinned Repère starts even when the execution policy blocks scripts.
- **The main window no longer runs off its screen** with a larger text size.
- **The main window opens maximized again** when it was closed minimized after being maximized.

#### Settings
- **Move to says why a domain's OUs couldn't be read**, in Repère's language, and reads them again each time the section shows.
- **Two copies of Repère open at once no longer overwrite each other's settings**: the **Move to…** OUs and the language.
- **Settings, kept open on what it can't save, keeps the keyboard**: Esc no longer goes to the main window.
- **A settings file another program keeps open is no longer taken for unreadable or empty** (a backup, an antivirus, a sync): Repère waits a little, then saves nothing over it, instead of moving it aside or losing settings from it. The **Move to** boxes then show what's saved.
- **The default password, encrypted on another computer or for another account, is no longer erased** by another change in **Settings › Passwords**.

### Documentation
- **Troubleshooting explains the new messages**: the forest's domains that couldn't be read at first start, the stale DNS record, the settings file in use, and the accounts left out when deleting users.
- **The screenshots are taken again** on this version, in French and English.
- **Administration says Specifications read from SCCM need the Configuration Manager console too**, as Next name does.

### Quality
- **The interface tests run in strict mode on GitHub**, in four parts side by side: a pull request runs only the sessions its changes touch, master runs them all.
- **The interface tests' environment variables only count with the sample AD**: on a real domain, they don't change the export folder, the limits, the timeouts or the update answer.
- **CI's actions, runner image and PowerShell, PSScriptAnalyzer and Pester versions are pinned.**
- **`tools\New-RepereRelease.ps1` refuses a release** whose commit isn't master's and the tag's, or that CI hasn't passed; the notes give the commit and the zip's SHA-256.
- **The real-domain check (`tests\Test-RepereAD.ps1`) sends what Repère sends**, from its own code, and searches a description holding `*` and `\`.

## 0.16.0 — 2026-12-01

### SCCM
- **Specifications shows SCCM's inventory when the computer can't be read**: off, not in DNS or too slow, the window opens by itself on its last inventory, under a banner that gives its date, amber then red as it ages. When access is denied or WinRM is closed, **Read from SCCM** offers it.
  - **Refresh** (F5) tries the computer first; **Copy** and **Export** say where the values come from.
  - It needs the site in **Settings › SCCM**, which also asks how often SCCM inventories computers (7 days by default).
- **Settings › SCCM › Test** also says whether this computer's inventory can be read, and through which server the site answers when it isn't the one in Settings.
- **SCCM checks are faster after the first one**: the console is loaded only once.
- **Next name… only asks SCCM about the names it offers**: the console stopped its answer at 1,000 computers, and in a large series, a name taken in SCCM could look free. A name taken in SCCM is skipped, and the count only counts AD's names.
  - Under the names offered, "Not in SCCM" becomes "Free in SCCM (with your access)", because SCCM may hide computers from your account.

### Computers, Users and Groups
- **The window no longer freezes during a change**: unlocking, **New password…**, enabling or disabling, adding or removing groups, **Save** in **Properties** and deleting BitLocker keys run in the background. You can keep searching.
  - A domain controller that doesn't answer within 45 seconds is no longer waited for: the report says "may have been made, check", in orange, because the change may have gone through.
- **A domain that doesn't answer no longer stops the search**: after 20 seconds, it's left out, the other domains are shown and the count says so ("no answer: 1"). **Properties**, **LAPS password** and **BitLocker keys** also give up after 30 seconds, instead of waiting without end.
- **Export and Copy rows follow the grid**: the columns shown, in their order, and the distinguished name last. A hidden column is no longer exported, such as **Email** on Users and **Managed by** on Groups, hidden by default.
  - On Computers, **Export** also gives **Online** and the IP address when the column is shown, and the exact date of the last logon. The file it suggests is named after the domain searched.
- **Windows errors are recognized in every language**, no longer only in French or English: access denied, computer unreachable, WinRM closed, SCCM site not found.
- **What's new is in English when Repère is**, as are the launcher's questions and the console's messages.

### Computers
- **A Windows release newer than Repère shows by its number** ("Windows 11 (build 26300)"), without an alert or a color: its end of support isn't known yet.
- **Windows 10 22H2**: the end-of-support alert reminds you that a computer enrolled in Extended Security Updates (ESU) stays protected.

### Security
- **A value read from AD always shows as it is**: a phone number, an office or a name that starts with a line break could be read as part of the window.
- **Remote tools refuse a computer name that isn't one**: Remote Desktop, Computer Management, Services, Event Viewer, Open C$ and Take control, as Remote PowerShell already did.
- **Repère.cmd only starts Windows's own programs**, never those of the folder the console is open in. Repère also starts from a read-only shared folder; **Administration** says how to set it up.
- **Disable and Move to… spare domain controllers again** and the computer Repère runs on when several computers are selected. In 0.15.1, they were only spared when selected alone.
- **Remote PowerShell always puts WinRM back as it was**: a scheduled task with its task's name, created by a user of the computer, could prevent it.
- **A password copied with Ctrl+C is protected as with Copy**: kept out of the clipboard history, and cleared after a minute (**New password**, **Settings › Passwords**).
- **Properties no longer reads a computer's LAPS password**, only when it expires.
- **The link to a new version only opens Repère's releases** on GitHub.

### Fixes
- **Searching by email finds every user** (**Name, logon name or email**, the manager, **Compare groups**): it only found those whose email starts like their login.
- **A `\` in a search is looked for as it is** instead of making the search fail: computer name, description, OU, system, group to add. In a description search, a `*` is a star too, no longer any text.
- **A notification that stays shown comes back** once the one that covered it is gone (an action under way, a failure).
- **LAPS password** also names the account of a legacy LAPS password.
- **Specifications › Export** works when the Documents folder has brackets in its name, and **Delete BitLocker keys** when the computer's name has braces.
- **Compare groups › Export** works when a login is "group" or "domain", or the same in two domains.
- **Next name…** leaves out a recent pattern saved wrong.

## 0.15.1 — 2026-11-23

### Computers, Users and Groups
- **What's new**: a window sums up what changed the first time a new version starts. **Settings › What's new** opens it again.
- **The window opens in the center of the mouse's screen**, in front of other programs, at its usual size.
- **The search time's tooltip** gives one domain per line, with the times aligned.

### Computers
- **Properties…** (right-click › Active Directory, or Alt+Enter): a computer's AD properties, even when it's off. You can change the description, the state, the OU, the location, **Managed by**, the groups and the protection from deletion there.
- **Next name…** and **Settings › SCCM** say in one line when to update the Configuration Manager console.

### Users
- **The new password is hidden** after **New password…**: the eye shows it, **Copy** copies it.

### Users and Groups
- **Properties**: past 10 groups, a box filters **Groups** and **Member of** by name or description.
