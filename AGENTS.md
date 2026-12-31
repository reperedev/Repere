# Repère: notes for coding agents

Repère is a PowerShell 7.5+ and WPF app that helps support technicians work with Active Directory. French interface, English translation, English code. [CONTRIBUTING.md](CONTRIBUTING.md) has the architecture, the translations, the screenshots and the releases.

## Commands

```powershell
# Run on sample data
pwsh -File "src\Repere - Recherche PC AD par description.ps1" -FakeAD

# Quick checks of the whole repository, about 30 s
pwsh -File tests\Test-Changed.ps1 -Quick

# Unit tests of the files changed; -List only names them
pwsh -File tests\Test-Changed.ps1

# One unit test file
Invoke-Pester -Path tests\Unit\Changelog.Tests.ps1

# Analyzer: errors block CI, and in src and tools a variable never used or an empty catch
Invoke-ScriptAnalyzer -Path . -Recurse -Settings ./PSScriptAnalyzerSettings.psd1
```

## Ask first

- **Anything that takes over the desktop**: `tests\Test-RepereUI.ps1`, `tests\Capture-Docs.ps1`, `tests\Test-Changed.ps1 -UI`. They open windows and press keys.
- **Anything that reaches a real domain or server**: Repère without `-FakeAD`, `tests\Test-RepereAD.ps1` without `-FakeAD`, and the `Test-*.ps1` scripts in `tools`.
- Pushing, opening a pull request, tagging, releasing.

## Rules

- `.ps1`, `.psm1` and `.psd1`: UTF-8 with exactly one byte order mark, CRLF. Files in `.githooks`: LF.
- All of `src` is dot-sourced into one scope. Never reuse a function or `$script:` variable name from another file, even in another case.
- Every text shown is French in the code, through `Tr` or XAML, with an entry in `src\Language.en.psd1`.
- AD, DHCP and SCCM calls run in the background: `Start-BackgroundRead` for reads, `Start-ADWrite` for changes. Never on the window's thread.
- DHCP is read-only, through `src\Dhcp.ps1`, and only asks servers that AD authorizes by FQDN.
- A new file in `src` needs an entry in `tests\TestMap.psd1`.
- A new parameter on an AD, DHCP or SCCM command must also exist in the fake module, in `src\FakeAD`.
- Read `REPERE_*` test variables only through `Get-TestHook`.
- `docs\fr` and `docs\en` keep the same pages and sections. `CHANGELOG.md` and `CHANGELOG.en.md` keep the same versions, sections and points.
- Docs images only come from `tests\Capture-Docs.ps1`.

## Traps

- Names ignore case: assigning `$rows` in a function with a `$Rows` parameter overwrites it.
- A button's `Tag` is its corner radius, not a place for data.
- Use a radio button's `Checked` event. `Click` doesn't fire from the arrow keys or a screen reader.
- Stop what runs in the background with `Stop-Shell`, never `BeginStop`, which can close Repère without a message.
- Give the Dispatcher its priority as an enum value, never as a string.
- A collapsed control isn't in UI Automation. A control's `x:Name` is its automation ID: renaming it breaks UI tests and screenshots.
- `@(...)[0]` on an empty array throws in strict mode. Use `| Select-Object -First 1`.
- Text from AD or the network may hold braces: pass it as an argument of `-f`, never as part of the format.
- The main script's name has spaces: quote it.
