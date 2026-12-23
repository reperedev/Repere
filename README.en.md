# 🧭 Repère

*[Français](README.md)*

The IT support tool for Active Directory. Find a computer, a user or a group from a few letters, in one domain or across the whole forest, then act on it without opening the console.

![The computers whose name contains ORD, with ORD-01 selected](docs/en/images/apercu.png)

- **[Computers](docs/en/computers.md)**: BitLocker keys, LAPS password, specifications, remote control, restart, the next free name of a series.
- **[Users](docs/en/users.md)**: unlocking, new passwords that are easy to dictate, groups, and deletion with a confirmation that says what goes with the account.
- **[Groups](docs/en/groups.md)**: their members, from the whole forest.
- **[DHCP](docs/en/dhcp.md)**: which device has an IP address, how full a scope is, and where to look for a free address. Read-only.

Repère acts with **your** rights: what your account can't do in the console, Repère can't do either.

## Install

You need:

- Windows, on a computer **joined to the domain**;
- the **RSAT tools for Active Directory** (the ActiveDirectory PowerShell module);
- **PowerShell 7.5** or later. If it's missing, Repère.cmd offers to install it.

Then:

1. Download `Repere-<version>.zip` from the [Releases](https://github.com/reperedev/Repere/releases).
2. Extract it wherever you like, for example `C:\Tools\Repere`.
3. Double-click **Repère.cmd**. To keep it handy, pin Repère to the taskbar once it's open.

Repère follows Windows's language the first time: French or English. To switch, go to **Settings › Appearance › Language**. When a new version is out, a dot shows on **Settings**.

## First steps

1. **Choose where to search**: one domain, or **All domains** in the forest.
2. **Type a few letters** of a name on the left (`ORD`), or of a description on the right (`reception`), then press Enter.
3. **Right-click** a result: every action is there, grouped by topic.

Switch pages with **Computers**, **Users**, **Groups** and **DHCP** at the top of the window (Ctrl+1 to Ctrl+4). What next: the [guide](docs/en/guide.md).

## Documentation

| You… | Start with |
|---|---|
| **use Repère** every day | The [guide](docs/en/guide.md): "I want to…", with pictures. The [tips and shortcuts](docs/en/tips.md). |
| **see a message** you don't understand | [Troubleshooting](docs/en/troubleshooting.md), by exact message. |
| **install Repère for a team** | [Administration](docs/en/administration.md): rights, launch options, SCCM, DHCP, settings. The [reference](docs/en/reference.md), for the details. |
| **want to change Repère** | [CONTRIBUTING.md](CONTRIBUTING.md). |

What changes from one version to the next: the [changelog](CHANGELOG.en.md) (in French before 0.15.1).

## License

[MIT](LICENSE). The fonts in `src/fonts` are under the SIL Open Font License 1.1.

Repère is an independent project. It isn't affiliated with, endorsed by or sponsored by Microsoft. Microsoft, Windows, Active Directory, PowerShell, BitLocker and Configuration Manager (SCCM) are trademarks of the Microsoft group of companies.
