# Contributing to Repère

This page is for people who want to change Repère's code or documentation. Using it is covered in the [README](README.en.md) (*[français](README.md)*). Coding agents: start with [AGENTS.md](AGENTS.md).

- [Run it without a domain](#run-it-without-a-domain)
- [How it's built](#how-its-built)
- [Tests](#tests)
- [Conventions](#conventions)
- [Texts and translations](#texts-and-translations)
- [Documentation and screenshots](#documentation-and-screenshots)
- [Release](#release)

## Run it without a domain

You need Windows and PowerShell 7.5 or later. Repère has no build step.

```powershell
git clone https://github.com/reperedev/Repere.git
cd Repere
pwsh -File "src\Repere - Recherche PC AD par description.ps1" -FakeAD
```

`-FakeAD` replaces Active Directory, DHCP and SCCM with sample data. Nothing leaves your computer. Without it, on a computer joined to a domain, Repère works on the **real** domain.

Useful with it:

| Option | Effect |
|---|---|
| `-Language en` | Starts in English. |
| `-ExtraFakeComputers 5000` | Adds computers, to see how a large domain behaves. |
| `-NoUpdateCheck` | Doesn't ask GitHub for a newer version. |

Your settings are read and saved in `%APPDATA%\Repere`, even with `-FakeAD`.

## How it's built

Repère is PowerShell 7 and WPF. The main script, `src\Repere - Recherche PC AD par description.ps1`, builds the window and dot-sources the other files into **one scope**. Each file starts with a comment that says what it does.

| Files in `src` | Role |
|---|---|
| `ComputerPage`, `UserPage`, `GroupPage`, `DhcpPage` | The four pages. `SearchPage` holds what Users and Groups share. |
| `ComputerActions`, `RemoteAccess`, `RestartDialog`, `ShadowSession` | What you do to a computer. |
| `ComputerDetails`, `UserDetails`, `GroupDetails` | The Properties windows. `UserDetails` has the window they share. |
| `PCSpecs`, `SpecsWindow` | Specifications: the reading, then the window. |
| `Background`, `StopShell` | Reads that would freeze the window: `Start-BackgroundRead`. How they're stopped: `Stop-Shell`. |
| `Dhcp`, `Sccm` | The only files that talk to DHCP and SCCM. Both only read. |
| `Theme`, `Settings`, `Language` | Look, saved settings, French and English. |
| `FakeAD\*.psm1` | The sample AD, DHCP and SCCM. |

**Reads and changes run in the background.** `Start-BackgroundRead` runs a command on another runspace, and its `-OnDone` block runs on the window's thread. `Start-ADWrite` does the same for changes to AD. Never call an AD cmdlet from an event handler.

## Tests

| Command | What it does | Takes |
|---|---|---|
| `pwsh -File tests\Test-Changed.ps1 -Quick` | The checks on the whole repository: encoding, translations, common mistakes. | 30 seconds |
| `pwsh -File tests\Test-Changed.ps1` | The unit tests of the files you changed. Names the UI sessions to run. | seconds to minutes |
| `pwsh -File tests\Test-Changed.ps1 -List` | Runs nothing: says what would run. | |
| `Invoke-Pester -Path tests\Unit` | Every unit test. | 8 minutes |
| `pwsh -File tests\Test-RepereUI.ps1 -Only UserDetail` | One session of UI tests. `-List` names them all. | varies |

The unit tests need Pester 5.7.1:

```powershell
Install-Module Pester -RequiredVersion 5.7.1 -Scope CurrentUser -Force -SkipPublisherCheck
```

**The UI tests take over the desktop**: they open Repère and press keys. Don't use the mouse or keyboard meanwhile.

**Turn on the pre-push hook** once per clone. It runs the quick checks before each push:

```powershell
git config core.hooksPath .githooks
```

CI runs PSScriptAnalyzer, the unit tests, and the UI sessions a pull request touches. To run the analyzer yourself (1.25.0; errors block, and in `src` and `tools` two warnings too: a variable never used and an empty `catch`):

```powershell
Invoke-ScriptAnalyzer -Path . -Recurse -Settings ./PSScriptAnalyzerSettings.psd1
```

`tests\TestMap.psd1` says which tests go with each file. **A new file in `src` needs an entry there.** For a change to `Test-RepereUI.ps1` itself, the sessions that go through the functions you changed run, or all of them for something they all use.

`tests\Test-RepereAD.ps1` checks Repère's AD commands against a real domain. It only reads, unless you give it `-Write` and a test account.

## Conventions

- **Code and comments are in English. The interface is in French first**, with an English translation.
- Comments say why, or what a function promises, not what the next line does.
- `.ps1`, `.psm1` and `.psd1` files are UTF-8 **with one byte order mark**, and CRLF.
- No function or script variable is defined in two files, not even in another case: they'd overwrite each other in the shared scope.
- Every control has a name for screen readers. A button with only an icon needs a tooltip or `AutomationProperties.Name`.
- A control's `x:Name` is also its UI Automation ID: the UI tests and the screenshots find it by that name.
- DHCP and SCCM are read-only. Tests check it for DHCP.
- Before an action that can't be undone, the confirmation gives the facts and leaves the decision to the technician.

Most of these are checked by the quick tests.

## Texts and translations

French text goes straight in the code, through `Tr` or in the XAML. Its English goes in `src\Language.en.psd1`:

```powershell
Tr 'Copier le nom'                      # in the code
@('Copier le nom', 'Copy name')         # in Language.en.psd1
```

- Text with values is a format string: `(Tr '{0} copié') -f $name`.
- Text in XAML is translated when the window loads.
- The `Language` tests fail when a text has no English.

## Documentation and screenshots

The user documentation is in `docs\fr` and `docs\en`: the same pages with the same sections, under translated names. Write the French first. `CONTRIBUTING.md` and `AGENTS.md` are in English only.

**Every image comes from `tests\Capture-Docs.ps1`**, on the sample AD. Never edit one by hand. The script takes over the desktop. From PowerShell 7:

```powershell
.\tests\Capture-Docs.ps1
.\tests\Capture-Docs.ps1 -Language en
.\tests\Capture-Docs.ps1 -Only dhcp, dhcp-adresse
```

- Each image is an entry of `$script:Captures`. `Save-Screenshot` takes a whole window. `Save-DocImage` crops it to some controls and adds numbered markers.
- The images have the same names in both languages.

Two changelogs, `CHANGELOG.md` and `CHANGELOG.en.md`, have the same versions, sections and points: **What's new** shows them in the app, and tests compare them. Keep each point's headline in bold.

A `####` line is a subtitle in its section. A section can have pictures, for a big change: a line `![what it shows](src/changelog/name.fr.png)` under its title or a subtitle, in both languages, 1280 pixels wide. **What's new** shows them, and a screen reader reads the text in brackets. They are made for that version, on the sample AD, and not by `Capture-Docs.ps1`.

## Release

1. Set `$script:RepereVersion` in the main script, and the version's date in both changelogs.
2. Merge to `master`, and wait for CI to pass there.
3. Tag that commit, then build:

```powershell
git tag -a v<version> -m "Repère <version>"
git push origin v<version>
.\tools\New-RepereRelease.ps1
```

`New-RepereRelease.ps1` needs `gh` signed in. It refuses to build unless `HEAD`, `origin/master` and the tag are the same commit, with CI passed. It writes the zip and its release notes to `dist`.

Other tools:

| In `tools` | For |
|---|---|
| `Test-DhcpRead.ps1` | Checking on site what the DHCP servers answer. |
| `Test-SccmInventory.ps1` | The same for SCCM's inventory. |
| `Test-WinRMEnable.ps1` | Trying how Repère turns WinRM on, on a real computer. |
| `New-RepereIcon.ps1` | Drawing the icon again. |
