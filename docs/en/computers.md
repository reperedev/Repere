# Computers

*[Français](../fr/ordinateurs.md) · [Guide](guide.md) · [Back to the README](../../README.en.md)*

- [Find a computer](#find-a-computer)
- [Check whether it's online](#check-whether-its-online)
- [Act on a computer](#act-on-a-computer)
- [Properties](#properties)
- [Help from a distance](#help-from-a-distance)
- [Specifications](#specifications)
- [BitLocker keys](#bitlocker-keys)
- [LAPS password](#laps-password)
- [Restart](#restart)
- [Manage the computer's account](#manage-the-computers-account)
- [Next name](#next-name)

## Find a computer

1. Open the **Computers** page (Ctrl+1).
2. Type part of the name on the left (`ORD-0`), or part of the description on the right (`reception`).
3. Press Enter.

One of the two boxes is enough. With both, Repère finds the computers that match both. To search some other way, change the search type:

| Search type | You type on the right |
|---|---|
| **Description contains**, **Description starts with** or **Description ends with** | part of the description: `reception`, `Julie Bertrand` |
| **No description** | nothing: this box goes away |
| **IP address** | the whole address: `10.0.1.14`. Repère asks DNS which name goes with it. |
| **BitLocker key ID** | at least the first 8 characters of the ID on the recovery screen |
| **List of names** | a list, pasted in: 200 names at most |

### Narrow it down with Advanced

**Advanced** adds criteria: the location (one OU, or every OU with a given name), the account's status, the OS and the last logon. **Reset** clears them all.

![The advanced search: disabled computers in the OUs named Communs, last logged on less than 2 weeks ago](images/avancee.png)

### Values in orange

A value in orange deserves a look. Hover over it to see why:

- **OS**: this version of Windows is no longer supported;
- **Last logon**: none for 90 days, or never. The computer is probably unused.

The last logon date is accurate to within 2 weeks.

## Check whether it's online

- When a search finds a single computer, Repère checks it on its own.
- For the others, select them (Ctrl+A for all), then click **Check online**.

The **Online** column gives the answer, with the IP address. The **Account** column is about something else: whether the account is enabled in AD.

## Act on a computer

Select one or more computers. The common actions are in the bar above the results, and all of them are in the right-click menu.

### The action bar

![The Computers page's action bar, with its thirteen buttons numbered](images/barre-ordinateurs.png)

| | Button | |
|---|---|---|
| 1 | **Remote Desktop** | Opens a new session. |
| 2 | **More remote tools** | [Take control, C$, services, restart…](#help-from-a-distance) |
| 3 | **Check online** | [Online or not, and its IP address.](#check-whether-its-online) |
| 4 | **Specifications** | [Hardware, Windows and network.](#specifications) |
| 5 | **Disable…** or **Enable** | The computer's account in AD. |
| 6 | **Edit description…** | F2 |
| 7 | **Move to…** | [Another OU.](#move-to-another-ou) |
| 8 | **Groups…** | The computer's groups, direct and inherited. |
| 9 | **Next free name of a series…** | [Ctrl+N](#next-name) |
| 10 | **BitLocker keys…** | [The recovery keys.](#bitlocker-keys) |
| 11 | **LAPS password…** | [The local administrator's password.](#laps-password) |
| 12 | **Copy name** | Ctrl+C |
| 13 | **Delete from AD…** | Del |

### The right-click menu

Its actions are grouped: **Active Directory**, **Keys and passwords**, **Remote tools**, **Restart** and **Copy**. From the keyboard: Shift+F10, or the Menu key.

![The right-click menu, with Quick access at the top and the Remote tools menu open](images/menu.png)

### Pin your actions to Quick access

**Quick access**, at the top of the right-click menu, keeps your favorite actions one click away.

1. Right-click a computer, then open the submenu that has the action.
2. Right-click **the action itself**.
3. Click **Pin to Quick access**.

![Right-clicking LAPS password… offers to pin it to Quick access](images/epingler.png)

- To remove an action, right-click it in Quick access, then choose **Unpin from Quick access**.
- To move it, drag it, or use Alt+↑ and Alt+↓.

## Properties

Double-click a computer (or press Alt+Enter). Its **Properties** show what AD knows about it, even when it's off.

![The Properties of ORD-01, laid out in cards](images/proprietes-ordinateur.png)

- **Change a value**: the cards have their own buttons, such as **Description…**, **Move…**, **Location…**, **Managed by…** or **Protect**.
- **Copy a value**: right-click it, then **Copy**.
- **Fold a card**: click its title. **Collapse all** and **Expand all** work on every card.
- **Read again**: F5.
- **See its DHCP lease**: **Read the lease**, in the [Network (DHCP)](dhcp.md#from-a-computers-properties) card.
- **An orange account password date**: never changed, or not for 60 days or more. Hover over it to see why. The computer normally changes it every 30 days, so it probably hasn't contacted the domain lately, or never joined it.

Up to 10 **Properties** windows can be open at once, for computers, users and groups together.

## Help from a distance

The arrow to the right of **Remote Desktop** opens the other tools.

![The More remote tools menu, opened from the arrow](images/bureau-a-distance.png)

| To | Choose |
|---|---|
| see the person's screen and help them | **Take control…** |
| open a session of your own | **Remote Desktop**. The person at the computer loses their screen. |
| find out who's signed in, without disturbing them | [**Signed-in users…**](#see-whos-signed-in) |
| open the computer's files | **Open C$** |
| apply policies right away | **Force policy update (gpupdate)** |
| open a console | **Computer Management**, **Services**, **Event Viewer** or **Remote PowerShell** |

You need to be an administrator of the computer.

### See who's signed in

1. Select one or more computers.
2. Right-click › **Remote tools** › **Signed-in users…**

The table fills in as the computers answer, with a row per user. A name opens the person's **Properties**, and a link lets you take control.

![Who's signed in to four computers](images/utilisateurs-connectes.png)

With several computers selected, use the right-click menu: the arrow beside **Remote Desktop** only works for one.

### Take control

1. Select the computer, then click the arrow and **Take control…**
2. Choose the person's session.
3. To watch without acting, uncheck **Control the mouse and keyboard (otherwise, view only)**.
4. Click **Take control**. The person has to accept.

![Taking control of a computer with two open sessions](images/prendre-la-main.png)

If it doesn't work, the domain is probably missing a setting: see [Administration](administration.md#take-control).

## Specifications

**Specifications…** reads the computer itself: hardware, Windows, network, monitors, battery, dock and programs. At the bottom, alerts point out what needs attention: a disk that's nearly full, a worn battery, a computer that hasn't restarted for a long time.

![A laptop's specifications: its alerts, its summarized sections and its three monitors](images/caracteristiques.png)

- **Go to …**, in an alert, opens the section it's about.
- **Copy** (Ctrl+C) gives the report as text, to paste into a ticket. **Copy this section** takes just one.
- **Export** saves it as JSON and text in `Documents\PCSpecs`. **Open folder** shows it.
- **Refresh** (F5) reads the computer again.
- Several windows can stay open, to compare two computers.

### When the computer can't be read

| Repère offers | What it does |
|---|---|
| **Enable WinRM** | Turns it on for the reading, then puts it back as it was. |
| **Read over DCOM** | Reads without WinRM, more slowly. |
| **Read from SCCM** | Shows the last SCCM inventory, without contacting the computer. |

If SCCM is set up, a computer that's off opens on its last inventory by itself. **A banner gives its date: the values are those of that day.** The exact rules: [Reference](reference.md#specifications-and-sccm).

## BitLocker keys

Select the computer, then **BitLocker keys…**. Each disk's newest key comes first.

![The BitLocker keys of a computer with two disks, one of them old](images/bitlocker.png)

- You can copy a key without showing it. The eye shows it.
- A copied key stays out of the Windows clipboard history, and is cleared from the clipboard after a minute.
- **Select old keys** checks the keys left behind by a reinstall or a replaced disk. Del deletes them, once you confirm.

**Is the person stuck on the blue recovery screen?** Ask them for the ID it shows, then search for it with the **BitLocker key ID** type. The first 8 characters are enough.

## LAPS password

Select one or more computers, then **LAPS password…**. Repère reads both Windows LAPS and legacy LAPS.

![The LAPS password of two computers](images/laps.png)

The password stays hidden until you click the eye, and can be copied without being shown. Repère neither saves nor logs it.

Once copied, it stays out of the Windows clipboard history, and is cleared from the clipboard after a minute.

## Restart

1. Select the computer, then right-click › **Restart** › **Restart…**
2. Choose the delay and the message. The preview shows what the person will read.
3. Click **Restart**.

![Restarting ORD-01: the delay, the message and its preview](images/redemarrer.png)

- The delay is 7 days at most.
- **Cancel restart** calls it off as long as the delay is running.
- **Save as defaults** keeps this delay and message for next time.
- Repère warns you when it's a domain controller, a server or your own computer.

## Manage the computer's account

| To | Do this |
|---|---|
| change the description | F2. With several computers selected, it's replaced on all of them. |
| disable or enable | **Disable…** or **Enable** |
| add to a group, or remove from one | right-click › **Active Directory** › **Add to a group…** or **Remove from a group…** |
| delete from AD | Del. The BitLocker keys go with the computer: copy them first if needed. |

Repère asks you to confirm before it disables or deletes, or enables several computers. Above 25 computers, you have to type how many there are. Repère never disables, moves or deletes a domain controller, or the computer it's running on.

Before you delete, the confirmation says whether the AD Recycle Bin is on. If it is, a domain admin can restore the computer's account for a certain number of days, with its groups and attributes. If not, it comes back without its groups or most of its attributes.

### Move to another OU

1. Select the computers, then **Move to…**
2. Choose the OU. The box at the top filters the list.
3. Click **Move**.

![Moving ORD-06 to the Kiosques OU](images/deplacer.png)

Is an OU missing? The [Move to](settings.md#move-to) page in Settings chooses which ones Repère offers.

## Next name

Finds the next free name of a series, in AD and, if you like, in SCCM.

1. Select a computer of the series, then press Ctrl+N. Repère recognizes the series: `ORD-0143` becomes `ORD-####`.
2. Copy the name it offers.

![The next names of the ORD-## series](images/prochain-nom.png)

With no computer selected, type a real name, or the start of one, then click a series under **Already in AD**.

> **The name isn't reserved.** Someone else may take it before you do.

To go further:

- **Change the series**: click a block of the name to fix it or make it vary.
- **Write a pattern**: `#` is a digit, `@` a letter. `ORD-@@@-####` gives `ORD-AAA-0001`.
- **Options**: random order, gaps to fill, a name to start from, characters to avoid (`IO0`).
- **Search** reads AD again, and SCCM if it's ticked.
- A disabled computer counts as taken.
- **Check in SCCM** needs [some setup](administration.md#sccm). What its answers mean: [Reference](reference.md#next-name-and-sccm).
