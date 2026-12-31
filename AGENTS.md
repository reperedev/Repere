# Repère: notes for coding agents

Repère is a PowerShell 7.6+ and WPF app that helps support technicians work with Active Directory. French interface, English translation, English code. [CONTRIBUTING.md](CONTRIBUTING.md) has the architecture, the translations, the screenshots and the releases.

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
- Code on a runspace sees none of the window's functions or `$script:` variables. Pass the ones it uses to `Start-BackgroundRead` or `Start-ADWrite` with `-Functions` and `-Variables`: it then reads those variables as `$script:` there. In the window's code, `-OnDone` included, `$script:` is right.
- DHCP is read-only, through `src\Dhcp.ps1`, and only asks servers that AD authorizes by FQDN.
- A new file in `src` needs an entry in `tests\TestMap.psd1`.
- A new parameter on an AD, DHCP or SCCM command must also exist in the fake module, in `src\FakeAD`.
- Read `REPERE_*` test variables only through `Get-TestHook`.
- `docs\fr` and `docs\en` keep the same pages and sections. `CHANGELOG.md` and `CHANGELOG.en.md` keep the same versions, sections and points.
- Docs images only come from `tests\Capture-Docs.ps1`.
- A comment stays true on its own: no mention of a chat, a review or what the code did before.

## Errors

- Decide what an error means from its code, type or ID, with `Get-ErrorKind` first. Never from its message: Windows translates it.
- Show it through `ConvertTo-FrenchError`. `Show-Dialog`, `Show-ActionNotice` and `Show-ActionReport` already do.
- A change that timed out is neither done nor failed. Read it with `Get-WriteAnswer`: when it's `Unsure`, say it may have been made, with `Get-WriteUnsureText`.
- Never report success before checking the result, even for a copy (`Set-ClipboardText` returns `$false`) or a saved setting (`Save-JsonSetting -PassThru`).
- One server that doesn't answer must not hold up the others.
- A lookup that decides what is deleted, changed or warned about never turns a failure into an empty answer. Say it couldn't be checked.
- A `catch` that ignores an error says so with `Write-Verbose`. The analyzer refuses an empty one, even with a comment in it.

## Security

- Escape outside text: `Get-LdapText` in an LDAP filter, `Get-ADFilterText` in a `-like` of `-Filter`, `ConvertTo-XamlValue` for a whole XAML attribute.
- Copy with `Set-ClipboardText`. For a secret, use `Set-SecretClipboard`, and `Register-SecretCopy` on its text box.
- Start Windows' programs by their full path, from `Get-WindowsProgram`, never by name alone.
- Never run text as code, with `Invoke-Expression` or `& ([scriptblock]::Create(...))`: an antivirus blocked it. Text may only be dot-sourced, for the functions it defines.

## Tests and pull requests

- Pester 6.3.0 only.
- Fix a bug by first writing a test that fails. Run any new test once against the broken code, and see it fail for the right reason.
- When a mistake could come back, add a `Find-` check to `tests\Unit\StaticAnalysis.ps1` and run it from `StaticChecks.Tests.ps1`, not only a line here.
- In the pull request, say what you ran and what you didn't.
- A script block sent to a remote computer (`Invoke-Command`) must run on Windows PowerShell 5.1.

## Traps

- Names ignore case: assigning `$rows` in a function with a `$Rows` parameter overwrites it.
- A script block made in a loop and run later (an event, `BeginInvoke`) reads the loop variable's last value. Give it its own with `.GetNewClosure()`.
- A button's `Tag` is its corner radius, not a place for data.
- Use a radio button's `Checked` event. `Click` doesn't fire from the arrow keys or a screen reader.
- Stop what runs in the background with `Stop-Shell`, never `BeginStop`, which can close Repère without a message.
- Give the Dispatcher its priority as an enum value, never as a string.
- A collapsed control isn't in UI Automation. A control's `x:Name` is its automation ID: renaming it breaks UI tests and screenshots.
- `@(...)[0]` on an empty array throws in strict mode. Use `| Select-Object -First 1`.
- Text from AD or the network may hold braces: pass it as an argument of `-f`, never as part of the format.
- The main script's name has spaces: quote it.
