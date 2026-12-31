# Users

*[Français](../fr/utilisateurs.md) · [Guide](guide.md) · [Back to the README](../../README.en.md)*

- [Find a user](#find-a-user)
- [The action bar](#the-action-bar)
- [Unlock an account](#unlock-an-account)
- [Give a new password](#give-a-new-password)
- [Properties](#properties)
- [Manage groups](#manage-groups)
- [Find a person's computer](#find-a-persons-computer)
- [Delete a user](#delete-a-user)

## Find a user

1. Open the **Users** page (Ctrl+2).
2. Type the start of the first name, last name, logon name or email, then press Enter.

`bert` finds Julie and Jean Bertrand. `julie b` finds only Julie.

![The Bertrands of two domains](images/utilisateurs.png)

| Search type | To find |
|---|---|
| **Name, logon name or email** | a person |
| **Locked out** | every account that's locked out |
| **Disabled** | every disabled account |
| **Description contains** | by description |
| **List of logon names** | several accounts at once: paste their logon names or emails |

## The action bar

![The Users page's action bar, with its nine buttons numbered](images/barre-utilisateurs.png)

| | Button | |
|---|---|---|
| 1 | **Properties…** | [The whole account.](#properties) A double-click opens it too. |
| 2 | **Unlock** | [Without touching the password.](#unlock-an-account) |
| 3 | **New password…** | [One user at a time.](#give-a-new-password) |
| 4 | **Disable…** or **Enable** | One or more users. |
| 5 | **Compare groups…** | [With two users selected.](#compare-two-peoples-groups) |
| 6 | **Add to a group…** | One or more users. |
| 7 | **Remove from a group…** | One or more users. |
| 8 | **Copy logon name** | Ctrl+C |
| 9 | **Delete from AD…** | [Del](#delete-a-user) |

## Unlock an account

1. Find the person. The **Status** column says **Locked out**.
2. Click **Unlock**. Their password doesn't change.

**Does the account keep locking?** Open its **Properties**: the **Lockout** card says since when it's been locked out, how many bad passwords there were and when the last one was. Often, a phone or a forgotten session is still using the old password.

## Give a new password

1. Select the person, then **New password…**
2. Keep the generated password, which is easy to dictate (`Apple-Cloud-Rabbit-47`), or choose **Other** to type your own.
3. Click **Reset**.
4. Dictate or copy the password. **It's only shown once.**

![A new password for Luc Lefebvre](images/reinitialiser.png)

- The person will have to change a generated password at their next logon.
- If the account's password never expires, only **Other** is available.
- If the account is locked out, **Also unlock the account** is already checked.
- Repère warns you if the account has expired or is disabled: a new password won't be enough.
- If the account must sign in with a smart card, **Reset** waits until you check **Reset this smart card account's password anyway**. Whoever knows the password can reach the network with it, without the card.
- Once copied, the password stays out of the Windows clipboard history, and is cleared from the clipboard after a minute.
- The number of words, or a password that's always the same, is set in [Settings](settings.md#passwords).

## Properties

Double-click a person.

![The properties of Marc Durand, locked out after 5 bad passwords](images/proprietes.png)

- **Change values**: **Edit…**, in a card. Enter saves, Esc cancels.
- **Change when the account ends**: **Change expiration…**
- **Open their manager**: click the name.
- **Open a group**: double-click it.
- **Copy a value**: right-click it, then **Copy**.
- **Fold a card**: click its title.

## Manage groups

**For one person**, open their **Properties**. Each group there is marked **Direct** or **Inherited**.

- **Add to a group…** adds some.
- Check direct groups, then **Remove…** takes the person out of them.

**For several people**, select them, then use **Add to a group…** or **Remove from a group…** in the action bar.

A change takes effect at the next logon.

**Privileged groups**, such as Domain Admins, can give rights over the whole domain. Repère asks for a second confirmation before it adds anyone to one. It also warns you when you remove your own account from one: you may not be able to undo it.

In **Remove from a group…**, "privileged group: not checked" means that Repère couldn't read this group: it may be privileged. You can still remove someone from it.

### Compare two people's groups

Handy when someone needs "the same access as" a colleague.

1. Select both people (Ctrl+click).
2. Click **Compare groups…**

![The groups of Julie Bertrand and Jean Bertrand, in three lists](images/comparer.png)

The window shows one person's groups, the other's, and the ones they share. Double-click a group to open it. **Compare with…**, in a person's **Properties**, does the same.

**Export** saves the comparison as CSV, for Excel. **Copy** takes the three lists as text.

## Find a person's computer

Right-click the person, then **User's computers**. In their **Properties**, it's the **Computers** button. Repère searches for the computers whose description holds their name.

## Delete a user

1. Select one or more accounts, then press Del, or right-click and choose **Delete from AD…**
2. Read the confirmation.
3. Click **Delete**. **Cancel** is the default button.

![The confirmation for Julie Bertrand: still enabled, with a mailbox, synced with Entra ID](images/supprimer-utilisateur.png)

**Can it be undone?** The confirmation says so first. With the AD Recycle Bin, a domain admin can restore the account for a certain number of days. Without it, the account comes back without its groups.

**What goes with the account?** The ⚠ lines point out what deserves attention: an account still enabled, a protected group, a mailbox, Entra ID, direct reports.

**Repère only refuses a few accounts**, named under **Left out**: yours, the domain's built-in accounts, interdomain trust accounts, and those protected from accidental deletion. The rest is your decision. Above 25 accounts, you have to type how many there are to confirm.

**Repère first saves a record of each account**, with its groups, manager and folders, in `%APPDATA%\Repere\Suppressions`. You can use it to recreate the account. Records over a year old are erased.

What Repère checks, what the record holds and how to restore an account: [Reference](reference.md#delete-a-user).
