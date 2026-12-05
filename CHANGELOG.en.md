# Changelog

Versions before 0.15.1 are described in French only, in [CHANGELOG.md](CHANGELOG.md).

## 0.16.2 — coming soon

### Security
- **Delete from AD… no longer shows BitLocker recovery passwords**: the confirmation gives the number of keys, their IDs and dates, and **Copy keys** reads the passwords only on request.
- **BitLocker keys hides the recovery passwords** until you click the eye, as **LAPS password** does, and Narrator no longer reads them in each key's name.
- **Generated passwords are stronger**: four words by default instead of three, drawn from lists of about 200 words that are easy to dictate (Apple-Cloud-Rabbit-Piano-47).
  - **Settings › Passwords** chooses how many, from 2 to 6: fewer words are easier to dictate, but easier to guess. Never under 14 characters, and the person always changes it at their next logon.
- **New password… hides the generated password** until you click the eye, as it does after the reset.
- **New password… recognizes smart card accounts**: it warns that a known password still gives network access, and **Reset** waits for a ticked box.
- **Remote PowerShell only trusts its own tasks to know how WinRM was**: a task created under a Repère name by a user of the computer could have WinRM stopped and disabled when Repère put it back.
- **Restart… warns for a domain controller, a server or the computer Repère runs on**, without preventing the restart.
- **The interface tests' environment variables only count with the sample AD**: on a real domain, they change neither the export folder, nor the limits, the timeouts or the update answer.

### Users
- **Save no longer writes back to AD a value changed meanwhile**: only the values changed in the card are sent. A value changed on both sides isn't overwritten: the card shows it in red with AD's, and **Save** again writes yours.
- **An expired account no longer shows "Active"**: the **Status** column says "Expired", in red, and **New password…** warns when the account is expired or disabled, since the new password alone won't let them sign in.
- **Lockout takes fine-grained password policies into account**: when one applies to the account, the card names it and counts bad passwords against its threshold, duration and window. If it can't be read, it's named without a threshold.
- **New password… says why "Must change it at next logon" is forced** for a generated or default password.
- **A long password goes on to a second line** in **Password reset**, instead of pushing **Copy** out of the window.

### Groups
- **Another domain's domain local groups, reached through nesting (AGDLP), are listed as inherited** in **Groups**, **Properties** and **Compare groups**.
- **A domain that doesn't answer is no longer asked again for 3 minutes by group reads**: they don't wait for it and say until when.
- **Compare groups reads each user on their domain's primary DC**: a group just added shows.
- **Add members… no longer offers the group's members**, and an account already in it counts as added instead of a failure.
- **A group's Properties keep the member search under way** when they're read again.
- **A group of exactly 200 members no longer shows as cut**.

### Computers
- **A slow read of one computer no longer holds up another's**: LAPS password, BitLocker keys, groups.
- **LAPS password and BitLocker keys opened from Properties show even if that window was closed while they were read**, instead of being lost without a word.
- **Take control works on Windows in any language** (German, Italian, Dutch…), and with a logon name that contains a space.
- **A stale DNS record is said as such**: when another computer answers to the name (Kerberos error 0x80090322), Specifications and the remote actions say so, instead of a computer that's off or a firewall.
- **Specifications stops when the connection to the computer is lost during the read**: the remaining sections no longer each wait out their timeout, and the window says so.
- **WinRM is put back when turning it on doesn't answer in time**: it could stay on for up to 4 hours while Repère said it wasn't. The report says it may have been turned on, and that it was put back, or when the computer will do it.
- **Closing Repère puts WinRM back** where only its windows used it (Specifications), within a few seconds at most. A terminal still open keeps it; the computer puts it back on its own after 4 hours or when it starts.
- **A terminal reopened while WinRM is being put back waits for it to finish** instead of being cut: Remote PowerShell then carries on and offers to turn WinRM on again.
- **A description edited before a move is no longer lost** by the search under way.
- **List of names keeps a pasted IP address whole**, instead of turning it into "10".
- **Advanced search reads the OUs again at each search**: a new or renamed OU is found by **Name starts with** without restarting Repère.

### Computers, Users and Groups
- **Esc or a new search during a change no longer brings back the rows from before it**: a disabled computer no longer shows as enabled, nor an unlocked account as still locked.
- **When the filters hide every row, the grid says so**, instead of "No … found" (Users, Groups).
- **The filter on Properties lists only searches the name and detail**: "dc", "name" or the domain name kept every row (a user's or computer's **Groups**, a group's **Member of**).
- **Remove from a group… says why** when the groups can't be read.
- **When a background read's result can't be shown, a notification says so**, instead of nothing.
- **The busy pointer no longer goes away** when one task ends while another is still running.
- **Searches, reads and changes no longer wait on each other** in a single-domain forest.
- **Properties and Specifications have Repère's icon in the taskbar**, and a pinned Repère starts even when the execution policy blocks scripts.
- **The main window no longer runs off its screen** with a larger text size.
- **The main window opens maximized again** when it was closed minimized after being maximized.

### Settings
- **Two copies of Repère open at once no longer overwrite each other's settings**: the **Move to…** OUs and the language.
- **Settings, kept open on what it can't save, keeps the keyboard**: Esc no longer goes to the main window.
- **A settings file another program keeps open is no longer taken for unreadable or empty** (a backup, an antivirus, a sync): Repère waits a little, then saves nothing over it, instead of moving it aside or losing settings from it. The **Move to** boxes then show what's saved.
- **The default password, encrypted on another computer or for another account, is no longer erased** by another change in **Settings › Passwords**.

## 0.16.1 — 2026-12-03

### Users
- **Users can be deleted from AD**: **Delete from AD…**, from the right-click menu, the action bar, Del or **Properties**, for one or more accounts. The confirmation says whether the forest can give a deleted account back (AD Recycle Bin), and what each one takes with it or leaves behind: still enabled, protected groups, mailbox, Entra ID, direct reports, home folder. **Cancel** is the default button.
  - Repère leaves out the account it runs as, built-in accounts, trusts between domains and accounts protected from accidental deletion; the rest is your call.
- **Before each delete, Repère saves the account's record** (SID, groups, manager, folders…) as JSON in `%APPDATA%\Repere\Suppressions`, to recreate it or put back what a restore without the AD Recycle Bin loses. Without a record, the account isn't deleted.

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
