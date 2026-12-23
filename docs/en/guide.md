# Repère guide

*[Français](../fr/guide.md) · [Back to the README](../../README.en.md)*

This guide is for those who use Repère every day. To install it for a team or set up the domain: [Administration](administration.md). The pictures show Repère's sample AD, whose names and descriptions are in French.

- [I want to…](#i-want-to)
- [The window](#the-window)
- [Search](#search)
- [Work with the results](#work-with-the-results)
- [The guide's pages](#the-guides-pages)

## I want to…

| Computers | |
|---|---|
| find a computer by its name, description or IP address | [Find a computer](computers.md#find-a-computer) |
| know whether it's online | [Check whether it's online](computers.md#check-whether-its-online) |
| take control, or open Remote Desktop | [Help from a distance](computers.md#help-from-a-distance) |
| see its hardware, its Windows and its programs | [Specifications](computers.md#specifications) |
| give someone a BitLocker key | [BitLocker keys](computers.md#bitlocker-keys) |
| read the local administrator's password | [LAPS password](computers.md#laps-password) |
| restart it, and warn the person | [Restart](computers.md#restart) |
| describe, move, disable or delete it | [Manage the computer's account](computers.md#manage-the-computers-account) |
| name a new computer | [Next name](computers.md#next-name) |

| Users and groups | |
|---|---|
| unlock an account, and find out why it was locked out | [Unlock an account](users.md#unlock-an-account) |
| give a new password | [Give a new password](users.md#give-a-new-password) |
| give someone the same access as a colleague | [Compare groups](users.md#compare-two-peoples-groups) |
| delete an account | [Delete a user](users.md#delete-a-user) |
| see or change a group's members | [See and change the members](groups.md#see-and-change-the-members) |

| DHCP and Repère | |
|---|---|
| find out which device has an IP address | [Who has this IP address?](dhcp.md#who-has-this-ip-address) |
| know whether a scope is full | [Read a scope](dhcp.md#read-a-scope) |
| find a free address | [Find a free address](dhcp.md#find-a-free-address) |
| change the theme, the text size or the language | [Appearance](settings.md#appearance) |
| save time | [Tips and shortcuts](tips.md) |
| understand a message | [Troubleshooting](troubleshooting.md) |

## The window

![The Computers page after a search for ORD, with ORD-01 selected and ten numbered markers](images/fenetre.png)

1. **The pages**: Computers, Users, Groups and DHCP (Ctrl+1 to Ctrl+4).
2. **The action bar**, for whatever is selected. Several buttons are just an icon: hover over them to read their name.
3. **The domain** to search, or **All domains**.
4. **The search type**: by description, by IP address, by list of names…
5. **The search box** (Ctrl+F). On Computers, it has two parts: the name on the left, the description on the right. The clock, on its right, brings back your recent searches.
6. **Search** (Enter).
7. **Export**, **Columns** and **Filters**, for the results.
8. **Filter results**: keeps the rows that contain a text.
9. **The results**. A right-click shows every action; a double-click opens the **Properties**.
10. **Settings**. A dot shows there when a new version is available.

The [DHCP](dhcp.md) page is different: its servers are on the left, and it only reads.

## Search

1. Choose the domain, or **All domains**.
2. Choose the search type.
3. Type a few letters, then press Enter.

- **F5** runs the search again. **Esc** stops it.
- A search that finds nothing says where it looked and suggests what to do next, such as **Search all domains**.
- When there are too many results, Repère stops at a limit. Narrow the search, or click **Show all**.

### Run a recent search again

Click the clock in the search box, or press ↓. **Clear recent searches** empties the list.

![The recent searches menu, open under the search box](images/recherches-recentes.png)

### Search for a list

1. Choose the **List of names** type (**List of logon names** for users).
2. Paste your list, copied from an email or a spreadsheet.
3. Press Enter.

The names that weren't found show above the results, with a **Copy** button.

## Work with the results

### Sort and filter

- **Sort**: click a column's header.
- **Keep the rows that contain a text**: type it in **Filter results**.
- **Filter a column**: click the funnel in its header, or right-click the header, then **Filter this column…**
- **Remove every filter**: right-click a header, then **Clear filters**.

![The OS column's filter: its values to check, and a box to search them](images/filtre-colonne.png)

In a column's filter, type a text and leave everything it finds checked: the filter then keeps whatever contains that text.

### Choose the columns

**Columns** shows or hides columns. Right-clicking a header gives the same choice. **Reset columns** goes back to the original ones. Drag a header to move its column.

![The Columns menu, where the columns shown are checked](images/colonnes.png)

### Copy and export

| To copy | Do this |
|---|---|
| the selected names (logon names on Users, IP addresses on DHCP) | Ctrl+C |
| the rows, with their columns | Ctrl+Shift+C |
| part of a text | drag over it, then Ctrl+C |

**Export** saves the rows and columns shown as CSV, for Excel. On the first three pages, each row's distinguished name is added at the end.

### Read the notifications

What happens in the background shows at the bottom of the window: an action that's done, a computer that can't be reached. When the action was on several computers, hover over the notification to read each one's result.

## The guide's pages

- [Computers](computers.md)
- [Users](users.md)
- [Groups](groups.md)
- [DHCP](dhcp.md)
- [Settings](settings.md)
- [Tips and shortcuts](tips.md)
- [Troubleshooting](troubleshooting.md)
