# Reference

*[Français](../fr/reference.md) · [Guide](guide.md) · [Administration](administration.md) · [Back to the README](../../README.en.md)*

The details of what Repère reads, saves and decides. For everyday use, the [guide](guide.md) is enough.

- [Delete a user](#delete-a-user)
- [Specifications and SCCM](#specifications-and-sccm)
- [Next name and SCCM](#next-name-and-sccm)
- [DHCP](#dhcp)

## Delete a user

### Accounts left out

- The account that runs Repère.
- The domain's built-in accounts: RID below 1000, `krbtgt`, and a read-only domain controller's `krbtgt_<n>`.
- Interdomain trust accounts.
- Accounts protected from accidental deletion. Repère never removes that protection on its own.

### What the confirmation checks

Repère reads each account on its domain's PDC, where it will be deleted.

**The forest's AD Recycle Bin**, from the *Recycle Bin Feature*'s `EnabledScopes`:

| AD Recycle Bin | What the confirmation says |
|---|---|
| enabled | A domain admin can restore the account for N days, with its groups and attributes. N comes from `msDS-deletedObjectLifetime`, else `tombstoneLifetime`, else 60. |
| disabled | They can only restore it without its groups, its manager or most of its attributes. |
| unreadable | Repère couldn't tell. |

**Each account**, starting with those that have a ⚠ line:

| Line | Where it comes from |
|---|---|
| ⚠ Still enabled, or disabled and since when | Last logon: `lastLogonTimestamp`, up to 14 days behind. When it was disabled: replication metadata. |
| Expired, with its last day | The day before `AccountExpirationDate`. |
| ⚠ Member of a protected group | `tokenGroups`, so nested groups count too. |
| ⚠ Was in a protected group | `adminCount = 1`. |
| ⚠ Mailbox | Exchange, which the deletion disconnects, or Exchange Online. |
| ⚠ Synced with Entra ID | The cloud account will be deleted at the next sync. |
| ⚠ Direct reports | They lose their manager. |
| Deleted with it | The objects the account holds, such as `ExchangeActiveSyncDevices`. |
| Left behind | Its home folder and roaming profile. |
| Member of N groups | |

With several accounts, a summary first counts what needs checking.

### What the record holds

One JSON file per account, in `%APPDATA%\Repere\Suppressions`, named after the date, the logon name and the domain: `2026-12-02_143005_srey_demo.local.json`.

| | |
|---|---|
| **Identity** | DN, objectGUID, SID, logon name, UPN, display name, first name, last name, employee ID |
| **Contact details** | email, `proxyAddresses`, phones (office, mobile), office |
| **Organization** | job title, department, company, manager, direct reports, description |
| **Access** | groups (`memberOf`), primary group |
| **Folders** | home folder and its drive, roaming profile, logon script |
| **Account** | enabled or not, creation date, expiration |
| **Deletion** | when, by whom, on which domain controller |

- The record holds no secrets, and isn't an audit log.
- If it can't be saved, the account isn't deleted. If AD refuses the deletion, the record is removed.
- It holds personal data. At each deletion, Repère erases the records over a year old, going by the date in their name. To keep one longer, copy it elsewhere.

### How the account is deleted

1. Repère reads the account again on the PDC, and leaves it out if it has become one of those it doesn't delete.
2. It saves the record, then deletes the account. If AD refuses because the account holds objects, Repère deletes those objects, then the account.
3. It looks for the account one last time. The row only leaves the list if the account can't be found. Otherwise, the report says so (⚠).

Any open **Properties** of the deleted accounts close.

### Restore an account

Repère doesn't restore accounts. With the AD Recycle Bin, a domain admin does it in Active Directory Administrative Center (**Deleted Objects**) or with `Restore-ADObject`. The rights it takes: [Administration](administration.md#deleting-users).

## Specifications and SCCM

These rules apply once a site is set in **Settings › SCCM**.

| The computer | Repère |
|---|---|
| is off, missing from DNS or too slow | shows its last SCCM inventory |
| answers, but denies access | shows the error, and offers **Read from SCCM** |
| answers, but without WinRM | offers **Enable WinRM**, **Read over DCOM** or **Read from SCCM** |

**The banner** gives the inventory's date. It's orange after two missed inventories, and red after four or when there's no date.

**What's different in an inventory**: the user becomes **Last user**. The monitors, the battery and the dock aren't in it.

**Refresh** (F5) always tries the computer first. Repère goes back to SCCM if the computer can't be reached, or if SCCM was chosen or shown since the computer was last read in that window. A computer that's reached but can't be read shows its error.

**When SCCM is no help either**, Repère says why: SCCM doesn't know the computer, discovered it without ever taking its inventory, or couldn't be read.

## Next name and SCCM

Repère only asks SCCM about the names it's about to offer. A name that SCCM has is skipped, without changing where the series picks up. For example, AD ends at `ORD-0100` and SCCM has `ORD-0101` and `ORD-0150`: the next name is `ORD-0102`.

| Answer | What it means |
|---|---|
| **In SCCM** | The name is taken. |
| **Free in SCCM (with your access)** | SCCM doesn't show it. If your account can only see some of the computers, a hidden name looks free. |
| **Couldn't check SCCM** | The reason follows. The name comes from AD alone. |

## DHCP

### What Repère reads, and when

| When | What's read |
|---|---|
| You open the page | AD's list of servers, then the servers added and their scopes |
| You choose a scope | its leases and reservations |
| You look at a scope in **Addresses** | its exclusions (`Get-DhcpServerv4ExclusionRange`), once; F5 and **Refresh all** have them read again |
| You select a lease, a reservation or an address of a scope | its gateway and DNS, then the server's if one is missing (`Get-DhcpServerv4OptionValue`), once; F5 and **Refresh all** have them read again |
| You search for a whole IP address | that address first, if its scope hasn't been read or was read more than a minute ago, then the scope if needed |
| **Refresh** (F5) | the leases, reservations and addresses in use of the scope shown; with no scope shown, everything |
| **Refresh all** (Ctrl+F5) | the list of servers, the servers added and the scopes already read |
| You click **Read the lease** in a computer's **Properties**, or press F5 there after that | its address in DNS, then its lease; AD's list of servers first, if it hasn't been read |

Nothing else is read, in the background or at intervals. **Expires** and "read 5 min ago" move with the clock, without reading again; so does a filter on **Expires**.

A folded server is still read: to stop that, remove it.

### Load and time limits

- One reading at a time per server, and eight servers at most at once. The **Network (DHCP)** card reads separately.
- Each server of a failover pair gives its scopes, in three small calls each. Only one of the two is asked for leases: the first by name, the other only if it fails.
- A list of servers that can't be read is read again after 5 minutes. A server that failed for the card isn't asked again for 5 minutes, except with F5 or **Refresh all**.

| Reading | Given up after |
|---|---|
| The list of servers, an address, exclusions, or the gateway and DNS | 30 seconds |
| A server | 60 seconds |
| A scope | 120 seconds |
| The **Network (DHCP)** card | 10 seconds for DNS, plus 30 per server added |

A server that can't be reached takes about twenty seconds to fail.

### What Repère doesn't show

- DHCPv6 and multicast scopes.
- The servers AD authorizes under an IP address or a short name: see [Troubleshooting](troubleshooting.md#-ad-entries-without-a-fqdn-never-read).

### Addresses in use

Repère shows the server's own count: leases, reservations and declined addresses. The failover state is read with the server, so **Refresh all** reads it again.

### From the device to the computer

- **Open computer** looks in AD for the lease's host name, first in the DHCP server's domain, and for the account of that name. So a computer renamed only in AD is found.
- A lease with no usable name (none, or **BAD_ADDRESS**) has no computer to open.
- The **Network (DHCP)** card starts from the first IPv4 address DNS gives for the computer's name. It doesn't ask the servers whose known scopes can't hold it, and stops at the first lease found.
