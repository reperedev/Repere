# Settings

*[Français](../fr/parametres.md) · [Guide](guide.md) · [Back to the README](../../README.en.md)*

The **Settings** button is at the top right. There's no save button: everything is saved when you leave a box, change page or close the window.

| Page | To set |
|---|---|
| [Appearance](#appearance) | the mode, theme, text and language |
| [Move to](#move-to) | the OUs offered |
| [Restart](#restart) | the delay and message offered |
| [Passwords](#passwords) | the password offered for a user |
| [SCCM](#sccm) | the site to query |
| **Shortcuts** | nothing: it lists the keyboard shortcuts |

Under the version number, **What's new** shows what the version brought. That window also opens by itself the first time a new version starts. When a newer version exists, a link lets you download it.

## Appearance

![The Appearance page: the mode and the themes](images/apparence.png)

- **Mode**: light, dark, or the same as the system.
- **Theme**: Repère's, then yours under **My themes**.
- **Theme colors**: **Customize colors** opens the chosen theme's colors right away. For one of Repère's themes, they're those of a copy. **Done** leads to its name and to **Save**; **Cancel** goes back to the themes.
- The text's **Font**, **Size** and **Weight**. **Default** puts them back as they were.
- **Density**: how tall the rows are.
- **Language**: French or English. **Restart Repère** applies it right away. Dates follow this language, not Windows' settings: `2026-01-15` and `09 h 30` in French, `1/15/2026` and `9:30 AM` in English. CSV exports keep `2026-01-15 09:30`.

In Windows' high contrast, Repère takes Windows' colors, whatever the theme.

### Create your theme

1. Click **Create a theme**. Under **Start from**, choose the theme to start with: one of Repère's or one of yours. **Copy this one** starts from the current theme and takes its name.
2. Give it a name and an **Accent color**: click the square, type the code after `#`, or take one of the colors offered. **High contrast** makes the theme black and white, with your accent, in both modes.
3. Choose the **Background**: **Neutral**, **Tinted** or **Intense**. Another accent or background replaces the colors of the theme you started from, not the ones you set.
4. If needed, **Customize colors** sets them one by one, in a small window beside Repère. Click a part of Repère to see its colors, or choose a group. Point at a color to see where it's used. An empty box follows the accent and the background. The arrow beside a color undoes its change. **Done** goes back to the theme, and so does **Cancel**, without these changes.
5. Click **Save**.

Repère takes the colors as you change them: at the top, **Light** and **Dark** are painted in the theme's colors for each mode. Click either one to see Repère in that mode. Nothing is kept until you **Save**; **Cancel** brings back the theme you had.

![The theme editor: the light and dark modes, the name, the theme to start from, the accent color and the background](images/editeur-theme.png)

Repère warns you when text becomes hard to read, but still lets you save. In the colors window, **Fix** changes the colors at fault just enough.

![The Theme colors window: the colors of the part of Repère clicked](images/couleurs-theme.png)

You can have 8 themes, to **Edit** or **Delete** whenever you like.

## Move to

Check the OUs that **Move to…** offers. A checked OU brings in the ones it contains. A domain with none checked offers them all.

## Restart

The delay and message that **Restart…** offers. In the message, `{delay}` and `{time}` are filled in. **Defaults** goes back to 5 minutes and Repère's message.

## Passwords

![The Passwords page: a generated password, with its number of words, or always the same one](images/mots-de-passe.png)

- **Generate a password that's easy to dictate**: 2 to 6 words, then two digits. 3 words by default. Never under 14 characters.
- **Always the same temporary password**: yours, kept encrypted for your account on this computer.
- **A typed password ("Other") must be changed too**: at the next logon, like the other two.

## SCCM

The **Site code**, the **Server** and **Hardware inventory, in days**: how often the site inventories computers (7 by default). **Test** says whether the site answers and whether this computer's inventory can be read.

What it takes to work: [Administration](administration.md#sccm).
