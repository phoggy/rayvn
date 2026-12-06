---
layout: default
title: "rayvn/theme"
parent: "Scripting"
grand_parent: API Reference
nav_order: 8
---

# rayvn/theme

Color themes.

## Functions

| | |
|---|---|
| [**showCurrentTheme**](#showcurrenttheme) | Display the currently active theme, optionally preceded by a prefix string. |
| [**showThemes**](#showthemes) | Display all available themes with color swatches at the given position, defaulting to 'after'. |
| [**setTheme**](#settheme) | Interactively prompt the user to select and apply a new theme. |
{: .list-table}

### showCurrentTheme()

Display the currently active theme, optionally preceded by a prefix string.

### showThemes()

Display all available themes with color swatches at the given position, defaulting to 'after'.

### setTheme()

Interactively prompt the user to select and apply a new theme. Note that any change will not apply to the
current process, only to new ones.


*args*

| | |
|---|---|
| `maxVisible` *(int)* | Max themes to display. 0 = fill available terminal rows; < 0 = clear screen then fill (default: 0). |
{: .args-table}
