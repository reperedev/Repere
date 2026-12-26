# DHCP

*[Français](../fr/dhcp.md) · [Guide](guide.md) · [Back to the README](../../README.en.md)*

Which device has an IP address, how full a scope is, and where to look for a free address. **Repère only reads**: nothing changes on the servers.

- [Get started](#get-started)
- [The DHCP page](#the-dhcp-page)
- [Who has this IP address?](#who-has-this-ip-address)
- [Find a device](#find-a-device)
- [Read a scope](#read-a-scope)
- [Find a free address](#find-a-free-address)
- [From a computer's Properties](#from-a-computers-properties)
- [Read again](#read-again)

## Get started

1. Open the **DHCP** page (Ctrl+4).
2. Click **Add or remove servers…**
3. Check the servers to read, then click **Apply**.
4. Click a scope to see its leases.

![Choosing the DHCP servers to read](images/dhcp-serveurs.png)

Repère only queries the servers you checked, and remembers them. If AD authorizes just one or two, they're read without choosing anything.

Does the page say a module is missing, or that access is denied? See [Troubleshooting](troubleshooting.md#dhcp).

## The DHCP page

![The DHCP page, with the Postes scope, ORD-01's lease selected and nine numbered markers](images/dhcp.png)

1. **The search** (Ctrl+F): a scope, a server or an IP address.
2. **Add or remove servers…**
3. **A server**. Click it to fold its scopes. The ⇄ sign joins two servers in failover.
4. **A scope**, with the percentage of its addresses in use.
5. **Refresh all**: reads every server again (Ctrl+F5).
6. **Refresh**: reads this scope again (F5).
7. **Open computer**: its **Properties** in AD. A double-click does the same.
8. **Leases**, **Reservations** or **Addresses**.
9. **Filter results**: searches within this scope's leases or reservations.

To widen the list of servers, drag its right edge. Double-click that edge to get the original width back.

## Who has this IP address?

1. Open the **DHCP** page (Ctrl+4).
2. Type the whole address in the box on the left, for example `10.0.1.14`.
3. Read the answer above the scope.

![The address 10.0.1.14 searched on the left; the answer, ORD-04, above the Postes scope, and its row selected among the leases](images/dhcp-adresse.png)

1. The address you searched for.
2. The answer: the device, its MAC address, when the lease ends, the scope and the server.
3. Its row, selected among the others. **Open computer** opens its **Properties**.
4. Closes the answer. Enter in the search box brings it back; Esc clears the search.

| The answer says | What it means |
|---|---|
| **10.0.1.14: ORD-04** | ORD-04 has a lease for this address. |
| **10.0.1.19: last lease, ORD-09** | The lease has expired. ORD-09 was the last to have it. |
| **10.0.8.20: reserved for IMP-ARCHIVE** | The address is kept for this device, which isn't using it right now. |
| **…: no lease** | The server hasn't given it to anyone. |
| **…: declined address** | A device found the address already taken: look for a conflict. |
| **…: not read** | The server didn't answer. The reason follows. |

> **"No lease" doesn't mean "free".** A device set up with a static address doesn't show in DHCP, and the address may be excluded from the range. Check before you give it out: see [Find a free address](#find-a-free-address).

- **Check also** names another scope that holds the address: the lease may be there.
- **read 3 h ago**: the server no longer answers, and this comes from the last reading.

From a computer's **Properties**, once its lease is read, **Show in DHCP** runs the same search for you.

## Find a device

| You know | Do this |
|---|---|
| its IP address | type it on the left: see [Who has this IP address?](#who-has-this-ip-address) |
| its name in AD | open its **Properties** from the Computers page: click **Read the lease** in the **Network (DHCP)** card |
| its scope, and its name or MAC address | open the scope, then type it in **Filter results**, on the right |

You can type the MAC address with or without separators. **The box on the left doesn't search the leases**: it finds a scope, a server or a whole IP address. When it finds nothing, a button looks for your text in the scope shown.

> **A name doesn't prove what a device is.** It's the name the device gave itself, and it may be borrowing another's.

## Read a scope

Click the scope, or type its name on the left and press Enter. At the top: its range, how long its leases last, its servers, its description, and how many addresses are in use and free. **The bar turns red from 90%.**

Select a lease or a reservation: the scope's **gateway** and **DNS** servers show under its range. They're the scope's own, or else the server's. A policy or a reservation can give a device others.

| A lease's status | What it means |
|---|---|
| **Active** | The device has the address. |
| **Reserved** | It has the address, which is kept for it. |
| **Expired** | It no longer has it. |
| **Offered** | The server is offering it. |
| **Declined** | The device found the address already taken. |

A reservation is **In use** or **Free**.

- **Copy**: right-click for the IP address (Ctrl+C), the MAC address, the name or the rows.
- **Columns** adds **Host name**, **Description**, **Server** and **Scope**.
- **Export** saves the rows shown as CSV. The file holds every device's name and MAC address: keep it where only your team can read it.
- **inactive**, beside a scope: it hands out no addresses.
- **failover: partner down**, or another state under the scope's name: one of the two servers has a problem. Tell whoever looks after them.

## Find a free address

1. Click the scope, then **Addresses**, beside **Leases** and **Reservations**. Each square is an address; the legend, at the bottom, says what it is.
2. Click **First free address**. **Next free address** goes on to the next one, then back to the start of the range.

   ![The Addresses view of the Postes scope: a square per address, the excluded range, the first free address chosen and the legend](images/dhcp-adresses.png)

3. Before you use it, check it from a computer on the same subnet:

   ```
   ping 10.0.1.10
   arp -a 10.0.1.10
   ```

> **"Free" means no lease and no reservation.** A device set up with a static address doesn't show in DHCP. A ping with no answer isn't enough, since a device may ignore it: if `arp -a` shows a physical address, the address is taken. A device that's switched off answers neither.

- **For a device you set up by hand**, take an address that is **Outside the range** or **Excluded**, and check it the same way. DHCP can give out a **Free** address at any time.
- **For a device that needs the same address every time**, a reservation is better. Repère doesn't create any: it only reads.

On the map:

- The line above gives the longest free stretch, or says what the chosen square is.
- **Reservation not in use** isn't **Free**: the address is kept for its device.
- The arrows go from square to square, and Ctrl+C copies the address. Enter or a double-click opens the computer; a right-click copies the IP address, the MAC address or the name. The other keys: [Keyboard shortcuts](tips.md#keyboard-shortcuts).
- An address you search for on the left is chosen on the map too.
- Repère reads the scope's exclusions when you open **Addresses**; F5 reads them again. **Exclusions not read**? See [Troubleshooting](troubleshooting.md#exclusions-not-read--an-address-shown-as-free-may-be-excluded).

**A scope larger than a /22** (more than 1,024 addresses) first shows a tile per /24, with how many of its addresses are taken, or **full** when none is free. Click a tile (or press Enter) to see its addresses; **All /24s** or Esc goes back to the tiles. The free address button goes from one block to the next by itself. Beyond a /14, there's no map: **Scope too large for the map.**

## From a computer's Properties

In the **Network (DHCP)** card, click **Read the lease**: it shows the computer's address, scope, server and when the lease ends. Repère asks DNS and the DHCP servers nothing until you click. After that, F5 reads the lease again too.

![The Network (DHCP) card in ORD-01's Properties: its address, server, scope and when the lease ends](images/dhcp-carte.png)

- **Show in DHCP** searches for this address on the DHCP page: the answer is above the scope, and the row is selected.
- **DNS gives … for …: an old record?** The address probably belongs to another computer, named under **Name in DHCP**.
- Is the card missing? See [Troubleshooting](troubleshooting.md#the-network-dhcp-card-isnt-there).

## Read again

Repère reads nothing in the background. It keeps what it has read until you read it again:

- **F5**: the scope shown;
- **Ctrl+F5**: every server added.

"read 5 min ago" gives the age of the reading; hover over it for the exact time. There's one exception: when you search for an address in a scope read more than a minute ago, Repère checks it with the server again.

What's read, and the time limits: [Reference](reference.md#dhcp).
