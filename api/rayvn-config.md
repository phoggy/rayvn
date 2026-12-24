---
layout: default
title: "rayvn/config"
parent: "Scripting"
grand_parent: API Reference
nav_order: 9
---

# rayvn/config

Configuration file support.

## Functions

| | |
|---|---|
| [**sourceConfigFile**](#sourceconfigfile) | Source only safe, static variable declarations from a config file or string into the current env. |
| [**extractSafeStaticVars**](#extractsafestaticvars) | Parse a bash config file or string, extracting only safe static variable declarations. |
| [**defineSetting**](#definesetting) | Declares a setting: a value a program keeps in its config file (~/.config/PROJECT/PROJECT.conf), which people can change with its config command (see configCommand) or by editing the file. |
| [**configValue**](#configvalue) | Gets a setting's value (see defineSetting): its environment variable's, its config file's or its default, or nothing. |
| [**configValueSource**](#configvaluesource) | Outputs where a setting's value comes from (see defineSetting). |
| [**configGroupKeys**](#configgroupkeys) | Sets an array to the keys of a group of settings (see defineSetting) that have a value in the config file, sorted. |
| [**setConfigValue**](#setconfigvalue) | Saves a setting's value in its config file (see defineSetting), keeping the rest of the file, comments included, as it is. |
| [**unsetConfigValue**](#unsetconfigvalue) | Removes a setting's value from its config file (see defineSetting), so that its default applies. |
| [**askSetting**](#asksetting) | Gets a setting's value (see configValue). |
| [**configEnvVars**](#configenvvars) | Adds the environment variables of a project's settings (see defineSetting --env), each with its setting's description, to an array for showCommonOptions --env-vars, in the order the settings were defined. |
| [**configCommand**](#configcommand) | A program's config command: shows, changes or removes the values of its settings (see defineSetting). |
{: .list-table}

### sourceConfigFile()

Source only safe, static variable declarations from a config file or string into the current env.
Nothing in it is run. What extractSafeStaticVars leaves out is reported on stderr and not set, and nor is a value that
is not a number for a variable that is already an integer. Variables declared with declare are global.


*args*

| | |
|---|---|
| `input` *(string)* | Path to a config file or a raw bash string to parse. |
| `prefixFilter` *(string)* | Optional variable name prefix to restrict which vars are sourced. |
{: .args-table}

### extractSafeStaticVars()

Parse a bash config file or string, extracting only safe static variable declarations.
Outputs only statements that assign static values: NAME=WORD, NAME=(WORD...) or declare -FLAGS NAME[=...], whose
values are quoted strings that expand nothing, or plain characters that are not special to bash. Every other
statement (a function, a command, a value with $ or `, anything after a value but a comment, ...) is left out, and
reported on stderr with its line number. Comments are left out too. So are variables that can change what
programs do: a name with only capitals, as those of the environment have, or that starts with _, GIT_, LD_, DYLD_
or rayvnTest_, or ends with _ or _proxy; and, after declare, a value in parentheses that is not an array's.


*args*

| | |
|---|---|
| `input` *(string)* | String or file path containing bash variable declarations to parse. |
| `prefixFilter` *(string)* | Only include variables matching this prefix (optional). |
{: .args-table}

### defineSetting()

Declares a setting: a value a program keeps in its config file (~/.config/PROJECT/PROJECT.conf), which people
can change with its config command (see configCommand) or by editing the file. A setting's value is, in order:
its environment variable's, if one is given and is not empty; the config file's, if not empty; or its default.
An empty value is the same as none, so a setting whose default can be turned off needs a word for that, e.g. none.
Settings must never be secrets: the file is plain text.


*usage*

`defineSetting [-p PROJECT] NAME TYPE DESCRIPTION [--default VALUE] [--env VAR] [--ask QUESTION] [--bare]`
{: .usage-signature}

| | |
|---|---|
| `-p PROJECT` *(string)* | The project whose config file holds it (default: ${currentProjectName}). |
| `NAME` *(string)* | The name: letters and digits, starting with a lowercase letter; or GROUP.KEY, for one of a group of settings kept together (KEY: letters, digits and _./@:-), or GROUP.* for any key in the group. |
| `TYPE` *(string)* | text, number (an integer), bool (true or false), path (a file or directory; a leading ~ is your home directory) or list (of words). |
| `DESCRIPTION` *(string)* | What it is for: shown by the config command, and written above it in the config file. |
| `--default VALUE` | Its value when none is set (for a list, words separated by spaces). |
| `--env VAR` | An environment variable that overrides it (for a list, words separated by spaces). |
| `--ask QUESTION` | askSetting asks this when it has no value, and saves the answer. |
| `--bare` | For GROUP.*: its settings are named by their KEY alone, which must then contain ':', e.g. bitwarden:server for sources.bitwarden:server. GROUP.KEY still names them too. A project can have one such group. The config command lists them by section, the part of KEY before the ':', e.g. bitwarden. |
| `--section TEXT` | For a setting of a bare group: the heading of its section in the config command's list. |
{: .usage-table}

### configValue()

Gets a setting's value (see defineSetting): its environment variable's, its config file's or its default, or
nothing. A path's leading ~ is replaced by your home directory. A list's words are set as an array, or output one
per line.


*usage*

`configValue [-p PROJECT] NAME [resultVar]`
{: .usage-signature}

| | |
|---|---|
| `-p PROJECT` *(string)* | The project of the setting (default: ${currentProjectName}). |
| `NAME` *(string)* | The setting's name. |
| `resultVar` *(stringRef)* | The variable to set (an array, for a list); if not given, the value is output. |
{: .usage-table}

### configValueSource()

Outputs where a setting's value comes from (see defineSetting): env (its environment variable), file (its config
file), default, or none.


*usage*

`configValueSource [-p PROJECT] NAME`
{: .usage-signature}

| | |
|---|---|
| `-p PROJECT` *(string)* | The project of the setting (default: ${currentProjectName}). |
| `NAME` *(string)* | The setting's name. |
{: .usage-table}

### configGroupKeys()

Sets an array to the keys of a group of settings (see defineSetting) that have a value in the config file, sorted.


*usage*

`configGroupKeys [-p PROJECT] GROUP arrayVar`
{: .usage-signature}

| | |
|---|---|
| `-p PROJECT` *(string)* | The project of the settings (default: ${currentProjectName}). |
| `GROUP` *(string)* | The group, e.g. sources for the settings sources.KEY. |
| `arrayVar` *(arrayRef)* | The array to set, e.g. to bitwarden.server for sources.bitwarden.server. |
{: .usage-table}

### setConfigValue()

Saves a setting's value in its config file (see defineSetting), keeping the rest of the file, comments included,
as it is. Fails if the value is not of the setting's type. A setting saved for the first time has its description
written above it, as a comment. An empty value (or no words, for a list) removes the setting, as unsetConfigValue
does, so that its default applies.


*usage*

`setConfigValue [-p PROJECT] NAME VALUE...`
{: .usage-signature}

| | |
|---|---|
| `-p PROJECT` *(string)* | The project of the setting (default: ${currentProjectName}). |
| `NAME` *(string)* | The setting's name. |
| `VALUE` *(string)* | The value: one, or any number for a list. |
{: .usage-table}

### unsetConfigValue()

Removes a setting's value from its config file (see defineSetting), so that its default applies.


*usage*

`unsetConfigValue [-p PROJECT] NAME`
{: .usage-signature}

| | |
|---|---|
| `-p PROJECT` *(string)* | The project of the setting (default: ${currentProjectName}). |
| `NAME` *(string)* | The setting's name. |
{: .usage-table}

### askSetting()

Gets a setting's value (see configValue); if it has none, asks its question (see defineSetting --ask) and saves the
answer in its config file, so that it is asked only once. Fails if there is no answer, or it is cancelled.


*usage*

`askSetting [-p PROJECT] NAME [resultVar]`
{: .usage-signature}

| | |
|---|---|
| `-p PROJECT` *(string)* | The project of the setting (default: ${currentProjectName}). |
| `NAME` *(string)* | The setting's name. |
| `resultVar` *(stringRef)* | The variable to set (an array, for a list); if not given, the value is output. |
{: .usage-table}

### configEnvVars()

Adds the environment variables of a project's settings (see defineSetting --env), each with its setting's
description, to an array for showCommonOptions --env-vars, in the order the settings were defined.


*usage*

`configEnvVars [-p PROJECT] arrayVar [NAME...]`
{: .usage-signature}

| | |
|---|---|
| `-p PROJECT` *(string)* | The project (default: ${currentProjectName}). |
| `arrayVar` *(arrayRef)* | An indexed array, to which each variable's name and description are appended in turn; or an associative array (name → description). |
| `NAME` *(string)* | Only these settings' variables, in this order (default: every setting's). |
{: .usage-table}

### configCommand()

A program's config command: shows, changes or removes the values of its settings (see defineSetting).


*usage*

`configCommand [-p PROJECT] [NAME [VALUE...]] [--unset NAME] [--path] [--edit]`
{: .usage-signature}

| | |
|---|---|
| `-p PROJECT` *(string)* | The project (default: ${currentProjectName}). |
| `(none)` | Show every setting: its value, and where it comes from. |
| `NAME` | Output the setting's value (for a list, one word per line). |
| `NAME` | VALUE...        Save the setting's value. |
| `--unset NAME` | Remove the setting's value, so that its default applies. |
| `--path` | Output the config file's path. |
| `--edit` | Open the config file in your editor (${VISUAL}, else ${EDITOR}, else vi), first adding a comment describing each setting that has none. |
{: .usage-table}
