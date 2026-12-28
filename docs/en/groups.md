# Groups

*[Français](../fr/groupes.md) · [Guide](guide.md) · [Back to the README](../../README.en.md)*

- [Find a group](#find-a-group)
- [See and change the members](#see-and-change-the-members)
- [Groups within groups](#groups-within-groups)

## Find a group

1. Open the **Groups** page (Ctrl+3).
2. Type part of the name, then press Enter.

![The groups whose name contains GG, with GG-Accueil selected](images/page-groupes.png)

| Search type | To find |
|---|---|
| **Name contains** | by name: `vpn` |
| **Description contains** | by description: `printers` |
| **No members** | empty groups |
| **List of names** | several groups at once: paste their names |

## See and change the members

Double-click the group. Its **Properties** list its members, from the whole forest.

![The properties of GG-Accueil, with its members](images/groupes.png)

- **Add**: **Add members…**, type the start of a name or logon name, then check. The same button is in the page's action bar.
- **Remove**: check direct members, then **Remove…**
- **Look for a member**: type the start of their name above the list. The list shows 200 members at most: search to find the others.
- **Open a member**: double-click it.

A change takes effect when the person next signs in, or when the computer next restarts.

Adding to a privileged group, such as Domain Admins, asks for a second confirmation: see [Manage groups](users.md#manage-groups).

## Groups within groups

The **Properties** also show, under **Member of**, the groups this group belongs to. Its members get their access. Double-click one of those groups to work your way up.

To find out where a person's access comes from, open their **Properties** instead: each of their groups is marked **Direct** or **Inherited**.
