---
layout: default
title: "rayvn/core"
parent: "Scripting"
grand_parent: API Reference
nav_order: 1
---

# rayvn/core

Core utilities, assertions and error handling.

| | |
|---|---|
| [**Output Functions**](#output-functions) | 8 functions |
| [**Error Functions**](#error-functions) | 8 functions |
| [**Argument Functions**](#argument-functions) | 3 functions |
| [**Variable Functions**](#variable-functions) | 3 functions |
| [**Assertion Functions**](#assertion-functions) | 15 functions |
| [**String Functions**](#string-functions) | 6 functions |
| [**Array Functions**](#array-functions) | 4 functions |
| [**Number & Random Value Functions**](#number--random-value-functions) | 6 functions |
| [**Time Functions**](#time-functions) | 3 functions |
| [**File System Functions**](#file-system-functions) | 20 functions |
| [**Process Functions**](#process-functions) | 5 functions |
| [**Environment Functions**](#environment-functions) | 5 functions |
| [**Compatibility Functions**](#compatibility-functions) | 4 functions |
{: .list-table}

## Output Functions

| | |
|---|---|
| [**echo**](#echo) | Like the builtin echo, but writes to rayvn's terminal device when stdout is a terminal, so that tests can capture it. |
| [**show**](#show) | Enhanced echo with text colors, styles, and standard echo options. |
| [**showCommonOptions**](#showcommonoptions) | Prints the common CLI options (version and help), then the debug options and environment variables sections. |
| [**showDebugOptions**](#showdebugoptions) | Prints debug options section. |
| [**showEnvVarOptions**](#showenvvaroptions) | Prints the environment variables section: your program's, then rayvn's own. |
| [**showHeader**](#showheader) | Print a styled section header with an optional subtitle. |
| [**showList**](#showlist) | Prints a numbered list of items, with right-aligned numbers padded to a consistent width. |
| [**showOption**](#showoption) | Prints a formatted option line with the option name padded to a description column. |
{: .list-table}

### echo()

Like the builtin echo, but writes to rayvn's terminal device when stdout is a terminal, so that tests can capture it.
It replaces the builtin, routing to the terminal device only when stdout is a TTY and rayvn is interactive; see
`startTtyCapture()`. When not interactive (e.g. rayvnTest_NonInteractive with stdout a TTY, as in a container started
with a tty), it writes to stdout. Pass '-' as the first arg to write to stdout directly (bypasses TTY routing, e.g.
when redirecting to another fd).

### show()

Enhanced echo with text colors, styles, and standard echo options.
Each FORMAT token applies to the immediately following TEXT arg only, then resets.
Multiple FORMAT tokens before a TEXT arg accumulate for that one TEXT arg.


*usage*

`show [-n] [-e|-E] [FORMAT|TEXT]...`
{: .usage-signature}

| | |
|---|---|
| `-n` | No trailing newline. |
| `-e` | Enable backslash escape interpretation. |
| `-E` | Suppress backslash escape interpretation. |
| `[FORMAT]` *(string)* | A format token (see NOTES); applies to the next [TEXT] arg. |
| `[TEXT]` *(string)* | A string to print with accumulated formats applied, then reset. |
{: .usage-table}

*notes*


Available formats:

- **Theme** `primary` `secondary` `accent` `success` `error` `warning` `info` `muted`
- **Semantic** `path` (a file system path: bright blue, with your home shown as ~, see tildePath),
  `url` (a URL, or a path that must be shown in full, e.g. to open in a browser: bright blue)
- **Style** `bold` `dim` `italic` `underline` `blink` `reverse` `strikethrough`
- **Foreground** `black` `red` `green` `yellow` `blue` `magenta` `cyan` `white` (and `bright-*` variants)
- **Background** `bg-black` `bg-red` `bg-green` `bg-yellow` `bg-blue` `bg-magenta` `bg-cyan` `bg-white` (and `bg-bright-*` variants)
- **256-color** `IDX` \<0-255\>
- **true-color** `RGB` \<R:G:B\>
- **Special** `nl` (insert newline), `glue` (suppress space before next arg), `literal` (the next arg is text,
  even if it is a format name or, as the first arg, starts with '-')

Any arg that is a format name is taken as a format, so put `literal` before a value that could be one: a
variable holding a name, a message or other data from outside your code, or a literal word such as "error".
The arg after `path` or `url` is always text, so it needs no `literal`.

While most modern terminals support 256-color or true-color (24 bit), stick to theme colors if
compatibility is a concern — they automatically fall back to 16-color. Also be aware that some terminals
do not support strikethrough.


*example*

```bash
show blue "blue text"
show bold red "bold red"
show -n yellow "no trailing newline"
show success "done"
show warning "check this"
show error "failed"
show italic underline green "italic underline green"
show bold blue "heading" "body text"                      # heading resets; body is plain
show cyan "colored" dim "dim, no color"                   # each arg gets its own format
show "Line 1" nl "Line 2"                                 # newline between args
show bg-blue white "white on blue"
show IDX 42 "256-color #42" RGB 52:208:88 "truecolor"
show "Wrote" path "${file}"                               # e.g. Wrote ~/notes/today.md
show "(default:" path "${configDir}" glue ")."            # suppress space before closing paren
show "Restored" bold literal "${itemName}"                # even if the name is, say, "error"
result="${ show bold green "ok"; }"                       # in command substitution
```

### showCommonOptions()

Prints the common CLI options (version and help), then the debug options and environment variables sections.
The older positional form, showCommonOptions [col] [includeDebug] [includeEnvVars] [envMap], still works.


*usage*

`showCommonOptions [--header] [--column N] [--no-debug] [--no-env] [--env-vars MAP]`
{: .usage-signature}

| | |
|---|---|
| `--header` | First print an "Options" header, as the debug and environment variables sections have; omit it to add the common options to the end of your own options. |
| `--column N` *(int)* | Column width for option alignment (default: 21). |
| `--no-debug` | Do not print the debug options section. |
| `--no-env` | Do not print the environment variables section. |
| `--env-vars VARS` *(arrayRef)* | Your program's environment variables, listed before rayvn's: an indexed array of names and descriptions in turn, listed in that order (see configEnvVars in rayvn/config), or an associative array (name → description), listed sorted by name. |
{: .usage-table}

*example*

```bash
showCommonOptions --header --column 25 --env-vars myEnvVars
```

### showDebugOptions()

Prints debug options section.


*args*

| | |
|---|---|
| `col` *(int)* | Column width for option alignment (default: 21). |
{: .args-table}

### showEnvVarOptions()

Prints the environment variables section: your program's, then rayvn's own.


*args*

| | |
|---|---|
| `col` *(int)* | Column width for option alignment (default: 21). |
| `[vars]` *(arrayRef)* | Your program's environment variables: an indexed array of names and descriptions in turn, listed in that order, or an associative array (name → description), listed sorted by name. |
{: .args-table}

### showHeader()

Print a styled section header with an optional subtitle.


*usage*

`showHeader [-u] [colorIndex] header [subtitle...]`
{: .usage-signature}

| | |
|---|---|
| `-u` | Convert header to uppercase. |
| `colorIndex` *(int)* | Color index: 0=bold, 1=primary, 2=accent, 3=secondary, 4=success, 5=warning, 6=error, 7=bold info. |
| `header` *(string)* | Header text printed in index color. |
| `[subtitle]` *(string)* | Subtitle text/formats printed via show. |
{: .usage-table}

*example*

```bash
showHeader "my header"                         # default bold header, no subtitle
showHeader -u "${text}" "my subtitle"          # uppercase bold header, plain subtitle
showHeader 1 "my header" italic "my subtitle"  # primary header, italic subtitle
```

### showList()

Prints a numbered list of items, with right-aligned numbers padded to a consistent width.


*usage*

`showList [--indent N] ...`
{: .usage-signature}

| | |
|---|---|
| `--indent N` *(int)* | Leading spaces before each item (default: 4). |
| `...` *(string)* | Items to list; each is numbered, and any lines after its first (e.g. from show's nl) are indented to line up under its text. |
{: .usage-table}

### showOption()

Prints a formatted option line with the option name padded to a description column.


*args*

| | |
|---|---|
| `option` *(string)* | The option name or flag to display. |
| `description` *(string)* | The description text to print after padding. |
| `descriptionColumn` *(int)* | Column position for the description (default: 21). |
{: .args-table}

*notes*


A description that would pass column 100 is wrapped at a word break, its continuation lines aligned with it.

## Error Functions

| | |
|---|---|
| [**bye**](#bye) | Exit, showing the stack if in debug mode: with status 0, or with an error message and status 1. |
| [**error**](#error) | Print an error message to stderr with a 🔺 prefix. |
| [**errorStream**](#errorstream) | Print each line of a piped stream in error color to stderr. |
| [**fail**](#fail) | Print an error and exit 1, optionally with a stack trace if in debug mode or explicitly with --trace. |
| [**invalidArgs**](#invalidargs) | Fail with a stack trace. |
| [**stackTrace**](#stacktrace) | Print a formatted call stack, optionally preceded by a message. |
| [**unknownArg**](#unknownarg) | Fail with "unknown argument: ARG". |
| [**warn**](#warn) | Print a warning message to stderr with a ⚠️ prefix. |
{: .list-table}

### bye()

Exit, showing the stack if in debug mode: with status 0, or with an error message and status 1. This is how usage
functions end, so that 'usage' (help) succeeds and 'usage "unknown argument: x"' fails.


*usage*

`bye [message [FORMAT|TEXT]...]`
{: .usage-signature}

| | |
|---|---|
| `[message]` *(string)* | Error message text; if given, the exit status is 1. |
| `[FORMAT]` *(string)* | A show format token; applies to the next [TEXT] arg. |
| `[TEXT]` *(string)* | Text to print with the preceding format applied. |
{: .usage-table}

### error()

Print an error message to stderr with a 🔺 prefix.


*usage*

`error message [FORMAT|TEXT]...`
{: .usage-signature}

| | |
|---|---|
| `message` *(string)* | Error message text. |
| `[FORMAT]` *(string)* | A show format token; applies to the next [TEXT] arg. |
| `[TEXT]` *(string)* | Text to print with the preceding format applied. |
{: .usage-table}

### errorStream()

Print each line of a piped stream in error color to stderr.


*example*

```bash
someCommand 2> >( errorStream )
```

### fail()

Print an error and exit 1, optionally with a stack trace if in debug mode
or explicitly with --trace. If _failHandler names a function (e.g. a command's
usage function), the message is delegated to it instead: rayvn/args generated
parsers set _failHandler for the duration of argument parsing so any failure —
including one raised by an assert* type checker — shows usage text instead of
a bare error. Callers wanting this behavior in other contexts may set
_failHandler themselves; it is always restored, never left dangling, by the
generated parsers.


*usage*

`fail [--trace] [message] [FORMAT|TEXT]...`
{: .usage-signature}

| | |
|---|---|
| `--trace` | Force a stack trace regardless of debug mode. |
| `[message]` *(string)* | Error message text. Without one nothing is printed (other than a stack trace), as in 'cmd \|\| fail' where cmd has already reported the error. |
| `[FORMAT]` *(string)* | A show format token; applies to the next [TEXT] arg. |
| `[TEXT]` *(string)* | Text to print with the preceding format applied. |
{: .usage-table}

### invalidArgs()

Fail with a stack trace. Shorthand for fail --trace on invalid arguments.


*usage*

`invalidArgs message [FORMAT|TEXT]...`
{: .usage-signature}

| | |
|---|---|
| `message` *(string)* | Error message text. |
| `[FORMAT]` *(string)* | A show format token; applies to the next [TEXT] arg. |
| `[TEXT]` *(string)* | Text to print with the preceding format applied. |
{: .usage-table}

### stackTrace()

Print a formatted call stack, optionally preceded by a message.


*usage*

`stackTrace [message [FORMAT|TEXT]...]`
{: .usage-signature}

| | |
|---|---|
| `[message]` *(string)* | Message text. |
| `[FORMAT]` *(string)* | A show format token; applies to the next [TEXT] arg. |
| `[TEXT]` *(string)* | Text to print with the preceding format applied. |
{: .usage-table}

### unknownArg()

Fail with "unknown argument: ARG".


*args*

| | |
|---|---|
| `arg` *(string)* | The unrecognized argument value. |
{: .args-table}

### warn()

Print a warning message to stderr with a ⚠️ prefix.


*usage*

`warn message [FORMAT|TEXT]...`
{: .usage-signature}

| | |
|---|---|
| `message` *(string)* | Warning message text. |
| `[FORMAT]` *(string)* | A show format token; applies to the next [TEXT] arg. |
| `[TEXT]` *(string)* | Text to print with the preceding format applied. |
{: .usage-table}

## Argument Functions

| | |
|---|---|
| [**booleanAsInteger**](#booleanasinteger) | Maps a boolean argument to 1 for true, 0 for false so that it can subsequently be tested using (( flag )). |
| [**parseCommonOptions**](#parsecommonoptions) | Parse and handle the common CLI options, help, version and debug, for scripts whose argument parsers were generated by rayvn before 0.6, which call it. |
| [**parseOptionalArg**](#parseoptionalarg) | Check if an argument matches an expected value, setting a result var via nameref. |
{: .list-table}

### booleanAsInteger()

Maps a boolean argument to 1 for true, 0 for false so that it can subsequently be tested using (( flag )).


*args*

| | |
|---|---|
| `arg` *(bool)* | The boolean argument: 'true' or 'false' (case in-sensitive), 1 or 0. |
| `resultRef` *(stringRef)* | Name of var to set result. |
{: .args-table}

*example*

```bash
local doX; booleanAsInteger "$1" doX           # Set doX
local doY; booleanAsInteger "${1:-true}" doY   # Set doY with default value.
```

### parseCommonOptions()

Parse and handle the common CLI options, help, version and debug, for scripts whose argument parsers were generated
by rayvn before 0.6, which call it; parsers generated since handle them themselves, so new code should not. Help
and version do not return: help calls your `usage()` function, which is assumed to exit, as it is when no args
remain. Returns the number of args it handled, so call shift $? immediately on return.


*args*

| | |
|---|---|
| `projectName` *(string)* | The project name, used to show the version. |
{: .args-table}

*example*

```bash
parseCommonOptions myProject "$@"; shift $?
```

### parseOptionalArg()

Check if an argument matches an expected value, setting a result var via nameref.


*args*

| | |
|---|---|
| `argMatch` *(string)* | Expected argument value to match against (e.g. `-n`). |
| `argValue` *(string)* | Actual argument value to test. |
| `argResultRef` *(stringRef)* | Name of var to set to result value on match. |
| `argNoMatchResultValue` *(string)* | Value to assign when no match. |
| `argMatchResultValue` *(string)* | Value to assign when match. |
{: .args-table}

*returns*

| | |
|---|---|
| `0` | matched |
| `1` | not matched |
{: .args-table}

*example*

```bash
local flag; parseOptionalArg '-n' "$1" flag 0 1 && shift          # sets flag to 1 and shifts on match, else sets to 0
local bool; parseOptionalArg '-n' "$1" bool false true && shift   # sets bool to 'true' and shifts on match, else sets to 'false'
```

## Variable Functions

| | |
|---|---|
| [**eraseVars**](#erasevars) | Overwrite one or more security sensitive variables with spaces then unset. |
| [**exportGlobalMaps**](#exportglobalmaps) | Register one or more associative arrays (passed by name) for export to child processes. |
| [**varDefined**](#vardefined) | Return 0 if a variable with the given name is defined, including empty or null-value vars. |
{: .list-table}

### eraseVars()

Overwrite one or more security sensitive variables with spaces then unset.
Handles scalar variables, indexed arrays, and associative arrays (maps).


*args*

| | |
|---|---|
| `varName` *(stringRef)* | Name of a variable to erase; may be repeated, silently ignored if unset. |
{: .args-table}

### exportGlobalMaps()

Register one or more associative arrays (passed by name) for export to child processes.
Bash cannot export associative arrays directly; this serializes them into an internal
exported variable. When a child process sources rayvn.up, the map(s) will be restored.
Needed when a script spawns a child process (e.g. via bash or exec) that sources rayvn.up
and calls functions that depend on the map. Not needed for subshells (`${ }` and `$( )`),
which inherit variables automatically. Call from a library _init function.


*args*

| | |
|---|---|
| `varName` *(mapRef)* | Name of an associative array to register; may be repeated. |
{: .args-table}

*notes*


Child processes get the map as it was when registered. After changing it, register it again: that replaces what was
registered for it before, here or in a parent process.


*example*

```bash
# In 'myproject/mylib' _init_myproject_mylib(),  build a lookup table, then register it so that
# child processes launched by the user's script (e.g. bash myOtherScript) see the populated map.
declare -gA myLookup=([foo]=1 [bar]=2)
exportGlobalMaps myLookup
```

### varDefined()

Return 0 if a variable with the given name is defined, including empty or null-value vars.

## Assertion Functions

| | |
|---|---|
| [**assertBool**](#assertbool) | Fail if the given argument is not "true", "false", 1 or 0. |
| [**assertCommand**](#assertcommand) | Run a command and fail if it exits non-zero or produces any stderr output. |
| [**assertDirectory**](#assertdirectory) | Fail if the given path does not exist or is not a directory. |
| [**assertExecutable**](#assertexecutable) | Fail if the given value is neither an executable file path nor the name of an executable found on PATH. |
| [**assertFile**](#assertfile) | Fail if the given path does not exist or is not a regular file. |
| [**assertFileDoesNotExist**](#assertfiledoesnotexist) | Fail if the given path already exists. |
| [**assertFileExists**](#assertfileexists) | Fails if the given path does not exist. |
| [**assertGitRepo**](#assertgitrepo) | Fail if the given directory (or PWD) is not within a git repository. |
| [**assertInt**](#assertint) | Fail if the given argument is not a positive or negative integer. |
| [**assertIsInteractive**](#assertisinteractive) | Fail with an error if not running interactively. |
| [**assertPathWithinDirectory**](#assertpathwithindirectory) | Fails if filePath is not located within dirPath, resolving symlinks before checking. |
| [**assertPositiveInt**](#assertpositiveint) | Fail if the given argument is not a positive integer or 0. |
| [**assertValidFileName**](#assertvalidfilename) | Fail if name is not a valid cross-platform filename component. |
| [**assertVarDefined**](#assertvardefined) | Fail if a variable with the given name is not defined. |
| [**assertVersion**](#assertversion) | Fail if the given argument is not a semantic version. |
{: .list-table}

### assertBool()

Fail if the given argument is not "true", "false", 1 or 0.

### assertCommand()

Run a command and fail if it exits non-zero or produces any stderr output.


*usage*

`assertCommand [--transform FUNC] [--quiet] [--error MSG] command...`
{: .usage-signature}

| | |
|---|---|
| `--transform FUNC` *(string)* | Function name called as FUNC "stderr" to transform stderr before use in failure messages. |
| `--quiet` | Suppress stderr content from the failure message. |
| `--error MSG` *(string)* | Custom failure message (default: stderr output or generic exit code message). |
| `...` *(string)* | The command and arguments to execute. |
{: .usage-table}

*example*

```bash
session="${ assertCommand --error "Failed to unlock" bw unlock --raw; }"

# For pipelines, wrap in eval:
assertCommand --transform myStderrTransform --error "Failed" eval 'cmd1 | cmd2 > "${file}"'
```

### assertDirectory()

Fail if the given path does not exist or is not a directory.

### assertExecutable()

Fail if the given value is neither an executable file path nor the name of an executable
found on PATH — a path (containing '/') is checked with assertFile plus the executable
bit; a bare name is resolved via PATH, which only ever finds executables. Lets a CLI
argument accept either a script path (e.g. bin/rayvn) or a plain executable name (e.g.
rayvn), matching how projects are named everywhere else.


*args*

| | |
|---|---|
| `value` *(string)* | A file path or bare executable name. |
{: .args-table}

### assertFile()

Fail if the given path does not exist or is not a regular file.


*args*

| | |
|---|---|
| `file` *(string)* | Path that must exist and be a regular file. |
| `description` *(string)* | Label used in the error message (default: "file"). |
{: .args-table}

### assertFileDoesNotExist()

Fail if the given path already exists.

### assertFileExists()

Fails if the given path does not exist.

### assertGitRepo()

Fail if the given directory (or PWD) is not within a git repository.


*args*

| | |
|---|---|
| `dir` *(string)* | Directory to check (default: ${PWD}). |
{: .args-table}

### assertInt()

Fail if the given argument is not a positive or negative integer. One with a leading 0 is refused, since bash
arithmetic would take it as octal: 030 as 24.

### assertIsInteractive()

Fail with an error if not running interactively.

### assertPathWithinDirectory()

Fails if filePath is not located within dirPath, resolving symlinks before checking.


*args*

| | |
|---|---|
| `filePath` *(string)* | Path to verify. |
| `dirPath` *(string)* | Directory that must contain filePath. |
{: .args-table}

### assertPositiveInt()

Fail if the given argument is not a positive integer or 0. A leading 0 is refused, as assertInt does.

### assertValidFileName()

Fail if name is not a valid cross-platform filename component.


*args*

| | |
|---|---|
| `name` *(string)* | Filename component to validate (not a full path). |
{: .args-table}

*notes*


Rejects: empty string, . .. / control characters <>:"\|?*

### assertVarDefined()

Fail if a variable with the given name is not defined.

### assertVersion()

Fail if the given argument is not a semantic version: MAJOR.MINOR.PATCH with optional
pre-release and/or build metadata suffixes (e.g. 1.2.3, 1.2.3-alpha.1, 1.2.3+build.5).

## String Functions

| | |
|---|---|
| [**containsAnsi**](#containsansi) | Return 0 if a string contains ANSI escape sequences, 1 otherwise. |
| [**padString**](#padstring) | Outputs a string padded to a given width, measuring visible length by stripping ANSI codes. |
| [**plural**](#plural) | Outputs a count and a noun, singular only if the count is 1, e.g. '1 item', '3 items', '0 items'. |
| [**repeat**](#repeat) | Outputs a string repeated N times, without a trailing newline. |
| [**stripAnsi**](#stripansi) | Outputs a string with any ANSI escape sequences removed. |
| [**trim**](#trim) | Outputs a string with leading and trailing whitespace removed. |
{: .list-table}

### containsAnsi()

Return 0 if a string contains ANSI escape sequences, 1 otherwise.

### padString()

Outputs a string padded to a given width, measuring visible length by stripping ANSI codes.


*args*

| | |
|---|---|
| `string` *(string)* | Target string. |
| `width` *(int)* | Minimum visible character width. |
| `position` *(string)* | Optional padding side: 'after'/'left' (default), 'before'/'right', or 'center'. |
{: .args-table}

### plural()

Outputs a count and a noun, singular only if the count is 1, e.g. '1 item', '3 items', '0 items'.


*usage*

`plural [-n] count noun [pluralNoun]`
{: .usage-signature}

| | |
|---|---|
| `-n` | Output only the noun, e.g. when the count is shown formatted. |
| `count` *(int)* | How many. |
| `noun` *(string)* | The singular noun. |
| `pluralNoun` *(string)* | The plural, if not the noun with an 's' added, e.g. 'entries'. |
{: .usage-table}

*example*

```bash
echo "Uploaded ${ plural "${count}" attachment; }"   # Uploaded 1 attachment
echo "${ plural 2 entry entries; }"                    # 2 entries
echo "${ printf "%'d" 1200; } ${ plural -n 1200 breach breaches; }"  # 1,200 breaches
```

### repeat()

Outputs a string repeated N times, without a trailing newline.


*args*

| | |
|---|---|
| `str` *(string)* | String to repeat. |
| `count` *(int)* | Number of repetitions. |
{: .args-table}

### stripAnsi()

Outputs a string with any ANSI escape sequences removed.

### trim()

Outputs a string with leading and trailing whitespace removed.

## Array Functions

| | |
|---|---|
| [**copyMap**](#copymap) | Copy all key-value pairs from one associative array to another. |
| [**indexOf**](#indexof) | Find the index of a matching element in an array, storing the result in resultRef (-1 if not found). |
| [**maxArrayElementLength**](#maxarrayelementlength) | Outputs the length of the longest element in an array. |
| [**memberOf**](#memberof) | Return 0 if item is a member of an array, 1 otherwise. |
{: .list-table}

### copyMap()

Copy all key-value pairs from one associative array to another.


*args*

| | |
|---|---|
| `src` *(mapRef)* | Name of the source map. |
| `dest` *(mapRef)* | Name of the destination map (must already be declared with `-A`). |
{: .args-table}

### indexOf()

Find the index of a matching element in an array, storing the result in resultRef (-1 if not found).


*args*

| | |
|---|---|
| `match` *(string)* | Match value; prefix with `-p` for prefix match, `-s` for suffix match, `-r` for regex, or -- if the value could be one of these. |
| `arrayRef` *(arrayRef)* | Name of the indexed array to search. |
| `resultRef` *(stringRef)* | Name of the variable to store the found index. |
{: .args-table}

*returns*

| | |
|---|---|
| `0` | match found |
| `1` | no match found |
{: .args-table}

### maxArrayElementLength()

Outputs the length of the longest element in an array.


*args*

| | |
|---|---|
| `arrayRef` *(arrayRef)* | Name of the indexed array to measure. |
{: .args-table}

### memberOf()

Return 0 if item is a member of an array, 1 otherwise.


*args*

| | |
|---|---|
| `item` *(string)* | Value to search for: any text, matched exactly, also if it starts with '-'. |
| `arrayRef` *(arrayRef)* | Name of the indexed array to search. |
{: .args-table}

## Number & Random Value Functions

| | |
|---|---|
| [**numericPlaces**](#numericplaces) | Outputs the number of decimal digits needed to represent integers up to maxValue. |
| [**padNumber**](#padnumber) | Outputs a number right-aligned, with leading spaces, in a field of at least the given width. |
| [**randomHexChar**](#randomhexchar) | Set a random hex character (0–9, a–f) via nameref. |
| [**randomHexString**](#randomhexstring) | Generate a random hex string of count characters, stored via nameref. |
| [**randomInteger**](#randominteger) | Set a variable to a random integer, optionally capped at maxValue (inclusive). |
| [**replaceRandomHex**](#replacerandomhex) | Replace every occurrence of a placeholder character in a string with random hex chars, in-place. |
{: .list-table}

### numericPlaces()

Outputs the number of decimal digits needed to represent integers up to maxValue.


*args*

| | |
|---|---|
| `maxValue` *(int)* | Largest value to represent; must be a positive integer. |
| `startValue` *(int)* | Index base: 0 (zero-indexed, default) or 1 (one-indexed). |
{: .args-table}

### padNumber()

Outputs a number right-aligned, with leading spaces, in a field of at least the given width.


*args*

| | |
|---|---|
| `number` *(int)* | Number to output. |
| `places` *(int)* | Minimum field width (default: 1). |
{: .args-table}

### randomHexChar()

Set a random hex character (0–9, a–f) via nameref.


*args*

| | |
|---|---|
| `resultRef` *(stringRef)* | Name of the variable to receive the result. |
{: .args-table}

### randomHexString()

Generate a random hex string of count characters, stored via nameref.


*args*

| | |
|---|---|
| `count` *(int)* | Number of hex characters to generate. |
| `resultRef` *(stringRef)* | Name of the variable to receive the result. |
{: .args-table}

### randomInteger()

Set a variable to a random integer, optionally capped at maxValue (inclusive).


*args*

| | |
|---|---|
| `intResult` *(stringRef)* | Variable to receive the result. |
| `maxValue` *(int)* | Optional inclusive upper bound; omits for full SRANDOM range. |
{: .args-table}

### replaceRandomHex()

Replace every occurrence of a placeholder character in a string with random hex chars, in-place.


*args*

| | |
|---|---|
| `replaceChar` *(string)* | The placeholder character to replace. |
| `replaceRef` *(stringRef)* | Name of the variable to modify in-place. |
{: .args-table}

*example*

```bash
myStr="XXXX-XXXX"
replaceRandomHex "X" myStr  # myStr becomes e.g. "3a7f-c209"
```

## Time Functions

| | |
|---|---|
| [**elapsedEpochSeconds**](#elapsedepochseconds) | Outputs elapsed seconds since a previously captured EPOCHREALTIME value (6 decimal places). |
| [**epochSeconds**](#epochseconds) | Outputs the current epoch time with microsecond precision via EPOCHREALTIME. |
| [**timeStamp**](#timestamp) | Outputs the current timestamp as a sortable string: YYYY-MM-DD_HH.MM.SS_TZ |
{: .list-table}

### elapsedEpochSeconds()

Outputs elapsed seconds since a previously captured EPOCHREALTIME value (6 decimal places).


*args*

| | |
|---|---|
| `startTime` *(string)* | Value previously captured from EPOCHREALTIME. |
{: .args-table}

### epochSeconds()

Outputs the current epoch time with microsecond precision via EPOCHREALTIME.

### timeStamp()

Outputs the current timestamp as a sortable string: YYYY-MM-DD_HH.MM.SS_TZ


*args*

| | |
|---|---|
| `timeZone` *(string)* | Optional time zone: 'local' (the system time zone), 'UTC', or a zone name such as 'America/Los_Angeles' (default: UTC). Fails for an unknown zone name, rather than silently using UTC as date does (e.g. for an abbreviation such as 'PDT'). |
{: .args-table}

## File System Functions

| | |
|---|---|
| [**baseName**](#basename) | Outputs the final component of a path, equivalent to basename. |
| [**binaryPath**](#binarypath) | Outputs the path to a binary, or fails with an optional custom error message if not found. |
| [**captureSecret**](#capturesecret) | Runs a command and stores its output, without trailing newlines, in a variable, like var="`${ command. |
| [**configDirPath**](#configdirpath) | Outputs the config directory path for the current or specified project, creating it if needed, optionally joined with fileName. |
| [**dirName**](#dirname) | Outputs the directory component of a path, equivalent to dirname. |
| [**ensureDir**](#ensuredir) | Create directory if it does not already exist. |
| [**makeDir**](#makedir) | Create a directory (and any missing parents), outputting the final path. |
| [**makeSecureTempDir**](#makesecuretempdir) | Create a unique temp directory backed by RAM when possible, storing the path in dirRef. |
| [**makeTempDir**](#maketempdir) | Create a unique temp directory in the session temp directory, outputting its path. |
| [**makeTempFifo**](#maketempfifo) | Creates a unique named pipe (FIFO) in the session temp dir, outputting its path. |
| [**makeTempFile**](#maketempfile) | Creates a unique temp file in the session temp dir, outputting its path. |
| [**readFile**](#readfile) | Read the entire contents of a file into a variable, without forking a subprocess. |
| [**secureTempShortage**](#securetempshortage) | Outputs why makeSecureTempDir did not use RAM-backed storage, if that is because too little of it is free, as a phrase to put in parentheses, e.g. 'it needs 164 MB, but only 64 MB is free in /dev/shm'. |
| [**setDirVar**](#setdirvar) | Set a nameref variable to the realpath of a directory, failing if the path is not a directory. |
| [**setFileVar**](#setfilevar) | Set a nameref variable to the realpath of a file, failing if the path is not a regular file. |
| [**showSecureTempAdvice**](#showsecuretempadvice) | After a warning that makeSecureTempDir did not use RAM-backed storage, says on stderr, once, that 'rayvn-tmp install' would avoid that. |
| [**tempDirPath**](#tempdirpath) | Outputs the session temp directory path, optionally appended with a file name. |
| [**tildePath**](#tildepath) | Outputs a path with the home directory prefix replaced by '~'. |
| [**withDefaultUmask**](#withdefaultumask) | Execute a command with umask 0022 (files readable by all, writable only by owner). |
| [**withUmask**](#withumask) | Execute a command with a temporary umask, restoring the original afterward. |
{: .list-table}

### baseName()

Outputs the final component of a path, equivalent to basename.

### binaryPath()

Outputs the path to a binary, or fails with an optional custom error message if not found.


*args*

| | |
|---|---|
| `name` *(string)* | Name of the binary to locate in PATH. |
| `errMsg` *(string)* | Error message if not found; defaults to "'${name}' not found". |
{: .args-table}

### captureSecret()

Runs a command and stores its output, without trailing newlines, in a variable, like var="`${ command; }`", but without
writing it to a file. Use it when the output is or contains a secret: bash 5.3 keeps what `${ }` captures in an unnamed
file in TMPDIR, which is on disk on macOS.


*args*

| | |
|---|---|
| `resultVar` *(stringRef)* | Name of the variable to receive the output. |
| `command` *(string)* | The command or function to run. For a pipeline, write a function. |
| `[arg...]` | Its arguments. |
{: .args-table}

*notes*


Returns the command's status.

The command runs in a subshell, so variables it sets are lost, and if it fails with fail(), the caller must check the
status. Do not pass secrets to external commands as arguments, where other processes can see them.


*example*

```bash
captureSecret passphrase phraze --words 5 || fail
```

### configDirPath()

Outputs the config directory path for the current or specified project, creating it if needed,
optionally joined with fileName.


*args*

| | |
|---|---|
| `-p PROJECT` *(string)* | Specify project name (default: ${currentProjectName}) |
| `fileName` *(string)* | Optional name of a file to append to the config dir path. |
{: .args-table}

### dirName()

Outputs the directory component of a path, equivalent to dirname.

### ensureDir()

Create directory if it does not already exist.

### makeDir()

Create a directory (and any missing parents), outputting the final path.


*args*

| | |
|---|---|
| `dir` *(string)* | Base directory path. |
| `subDir` *(string)* | Optional subdirectory to append before creating. |
{: .args-table}

### makeSecureTempDir()

Create a unique temp directory backed by RAM when possible, storing the path in dirRef.


*args*

| | |
|---|---|
| `dirRef` *(stringRef)* | Variable to receive the directory path. |
| `isRamBackedRef` *(stringRef)* | Optional variable name; receives 1 if RAM-backed, 0 if disk-backed (default temp). |
| `sizeMb` *(int)* | Optional space needed in MB (default: 64), which is also the size of an hdiutil RAM disk. |
{: .args-table}

*notes*


Strategy, in order of preference:
  1. Existing tmpfs/shm (set by rayvn-tmp or Linux /dev/shm), if sizeMb is free there: zero overhead.
  2. hdiutil RAM disk (macOS only, no sudo required): well under a second to format and mount. It is APFS, which
     keeps file names as given, and at least 8 MB. It is mounted in the session temp directory, where no other user
     can reach it, and detached when the process (or subshell) that made it exits, or, if that was killed, when the
     next rayvn program starts. Making it is given 30 seconds a step; if a step takes longer, 3. is used.
  3. A directory on disk: no overhead, but not RAM-backed; isRamBackedRef receives 0.

Callers that require RAM-backing (e.g. to ensure sensitive data never touches disk) should
check isRamBackedRef and warn or abort when it is 0. rayvnTest_NoRamTemp skips 1 and 2, so that
callers' handling of disk-backed storage can be tried and tested.

### makeTempDir()

Create a unique temp directory in the session temp directory, outputting its path.


*args*

| | |
|---|---|
| `dirName` *(string)* | Optional; see tempDirPath `-r`. |
{: .args-table}

### makeTempFifo()

Creates a unique named pipe (FIFO) in the session temp dir, outputting its path.


*args*

| | |
|---|---|
| `fileName` *(string)* | Optional; see tempDirPath `-r`. |
{: .args-table}

### makeTempFile()

Creates a unique temp file in the session temp dir, outputting its path.


*args*

| | |
|---|---|
| `fileName` *(string)* | Optional; see tempDirPath `-r`. |
{: .args-table}

### readFile()

Read the entire contents of a file into a variable, without forking a subprocess.
Trailing newlines are stripped, matching command substitution behavior. Fails if the file does not exist or cannot
be read. For text only: reading stops at the first NUL byte.


*usage*

`readFile [-p] file resultVar`
{: .usage-signature}

| | |
|---|---|
| `-p` | Preserve trailing newlines instead of stripping them. |
| `file` *(file)* | Path to the file to read. |
| `resultVar` *(stringRef)* | Name of variable to receive the file contents. |
{: .usage-table}

### secureTempShortage()

Outputs why makeSecureTempDir did not use RAM-backed storage, if that is because too little of it is free, as a phrase
to put in parentheses, e.g. 'it needs 164 MB, but only 64 MB is free in /dev/shm'. Outputs nothing otherwise.


*args*

| | |
|---|---|
| `sizeMb` *(int)* | Optional space needed in MB, as given to makeSecureTempDir (default: 64). |
{: .args-table}

### setDirVar()

Set a nameref variable to the realpath of a directory, failing if the path is not a directory.


*args*

| | |
|---|---|
| `resultVar` *(stringRef)* | Name of variable to receive the resolved directory path. |
| `dirPath` *(string)* | Path to the directory (must exist and be a directory). |
| `description` *(string)* | Label used in error messages. |
{: .args-table}

### setFileVar()

Set a nameref variable to the realpath of a file, failing if the path is not a regular file.


*args*

| | |
|---|---|
| `resultVar` *(stringRef)* | Name of variable to receive the resolved file path. |
| `filePath` *(string)* | Path to the file (must exist and be a regular file). |
| `description` *(string)* | Label used in error messages. |
{: .args-table}

### showSecureTempAdvice()

After a warning that makeSecureTempDir did not use RAM-backed storage, says on stderr, once, that 'rayvn-tmp install'
would avoid that. Says nothing where it would not: on Linux, if it is installed already, if more space was needed than it
provides, or with Nix, which does not put rayvn-tmp on the user's PATH.


*args*

| | |
|---|---|
| `sizeMb` *(int)* | Optional space needed in MB, as given to makeSecureTempDir (default: 64). |
{: .args-table}

### tempDirPath()

Outputs the session temp directory path, optionally appended with a file name. Does not create the file or dir.


*usage*

`tempDirPath [-r] [fileName]`
{: .usage-signature}

| | |
|---|---|
| `-r` | Replace 'X' chars in fileName with random hex chars, or generate an 8-char hex name if fileName is omitted. Ensures that no name collisions occur, regenerating name up to 16 times if required. |
| `fileName` *(string)* | Optional file name to append to the temp dir path. |
{: .usage-table}

### tildePath()

Outputs a path with the home directory prefix replaced by '~'. If the home directory's path has a symlink in it, a path
in which that is resolved, as by realpath, is recognized too.

### withDefaultUmask()

Execute a command with umask 0022 (files readable by all, writable only by owner).

### withUmask()

Execute a command with a temporary umask, restoring the original afterward.


*args*

| | |
|---|---|
| `newUmask` *(string)* | Umask to set for the duration (e.g. 0022, 0077). |
| `command` *(string)* | Command and arguments to execute. |
{: .args-table}

## Process Functions

| | |
|---|---|
| [**addExitHandler**](#addexithandler) | Register a shell command to be executed at exit, in registration order. |
| [**executeClean**](#executeclean) | Execute a command with rayvn internal variables unset, simulating a clean environment. |
| [**popIFS**](#popifs) | Pop a previously pushed IFS value, restoring IFS to its prior state. |
| [**pushIFS**](#pushifs) | Push a new value onto the IFS stack and set IFS to that value. |
| [**setDebug**](#setdebug) | Enable debug mode. |
{: .list-table}

### addExitHandler()

Register a shell command to be executed at exit, in registration order; with --last, after all the others (in
registration order among those), e.g. to close a log that the others may still write to.


*usage*

`addExitHandler [--last] [--main] command`
{: .usage-signature}

| | |
|---|---|
| `--last` | Run it after the handlers registered without `--last`. |
| `--main` | Run it in the main shell rather than in a subshell (see NOTES). It must not exit or fail. |
| `command` *(string)* | The command to run. |
{: .usage-table}

*notes*


Each command runs in a subshell, so that if it fails or exits, the handlers after it still run, the session's temp
files are still removed, and the program's exit status is kept. It sees the program's variables, but cannot change
them for a later handler, nor its file descriptors: one that must do so needs --main, as does one that compares
BASHPID. Handlers cannot use spinners, which have already been stopped, and run with INT, TERM and HUP ignored, so
that a second ctrl-c does not cut the cleanup short: they should not wait for long.

### executeClean()

Execute a command with rayvn internal variables unset, simulating a clean environment.

### popIFS()

Pop a previously pushed IFS value, restoring IFS to its prior state.


*example*

```bash
pushIFS $'\n'
popIFS
```

### pushIFS()

Push a new value onto the IFS stack and set IFS to that value.
Use popIFS to restore the previous value.


*args*

| | |
|---|---|
| `newIFS` *(string)* | The new IFS value. |
{: .args-table}

*example*

```bash
pushIFS $'\n'
for item in ${list}; do ...
popIFS
```

### setDebug()

Enable debug mode.


*usage*

`setDebug [OPTIONS]`
{: .usage-signature}

| | |
|---|---|
| `--debug` | Enable debug, write output to log file and show on exit. |
| `--debug-new` | Enable debug, clear log file, write output to log file and show on exit. |
| `--debug-out` | Enable debug, write output to the current terminal. |
| `--debug-tty TTY` *(string)* | Enable debug, write output to the specified TTY (e.g., /dev/ttys001). |
| `--debug-tty .` | (string)  Enable debug, write output to the TTY path read from ~/.debug.tty. |
{: .usage-table}

## Environment Functions

| | |
|---|---|
| [**canOpenUrls**](#canopenurls) | Succeeds if a URL or file can be opened for the user to see (see openUrl). |
| [**downloadsDir**](#downloadsdir) | Outputs your downloads directory, where browsers and file transfers put files (it may not exist). |
| [**listRayvnProjects**](#listrayvnprojects) | Set the named associative array to the rayvn projects found from the PATH, as each project's name to the directory holding its rayvn.pkg and lib. |
| [**openUrl**](#openurl) | Open a URL in the default browser (macOS: open, Linux: xdg-open). |
| [**projectVersion**](#projectversion) | Outputs the version string for a rayvn project, reading its rayvn.pkg file. |
{: .list-table}

### canOpenUrls()

Succeeds if a URL or file can be opened for the user to see (see openUrl): not in an SSH session, where it would
open on the remote machine's screen if anywhere, and on Linux only with a graphical display and xdg-open. Setting
rayvnTest_NoDisplay makes it fail, as without a display.

### downloadsDir()

Outputs your downloads directory, where browsers and file transfers put files (it may not exist): on macOS,
~/Downloads; on Linux, XDG_DOWNLOAD_DIR, from the environment or else from ~/.config/user-dirs.dirs, where desktops
set it (e.g. with a name in your language), and otherwise ~/Downloads. The file is read, never run.

### listRayvnProjects()

Set the named associative array to the rayvn projects found from the PATH, as each project's name to the directory
holding its rayvn.pkg and lib. A project is found from a PATH directory DIR as a checkout (DIR/../rayvn.pkg) or as
installed by Homebrew or Nix (DIR/../share/NAME/rayvn.pkg). One found more than once keeps the first, as the PATH
would find its command.


*usage*

`listRayvnProjects [-c] projectsRef`
{: .usage-signature}

| | |
|---|---|
| `-c` | Only checkouts, not installed projects. |
| `projectsRef` *(mapRef)* | The associative array to set. |
{: .usage-table}

*example*

```bash
local -A projects=()
listRayvnProjects projects
for name in "${!projects[@]}"; do echo "${name}: ${projects[${name}]}"; done
```

### openUrl()

Open a URL in the default browser (macOS: open, Linux: xdg-open). Fails if it cannot be opened for the user to see
(see canOpenUrls), e.g. in an SSH session.


*args*

| | |
|---|---|
| `url` *(string)* | The URL to open. |
{: .args-table}

### projectVersion()

Outputs the version string for a rayvn project, reading its rayvn.pkg file.


*args*

| | |
|---|---|
| `projectName` *(string)* | Name of the project (e.g. 'rayvn', 'valt'). |
| `verbose` *(string)* | If non-empty, appends the release date, or "development", and the commit, if known: that a Nix build was made from, or that is checked out. |
{: .args-table}

## Compatibility Functions

| | |
|---|---|
| [**header**](#header) | Deprecated: the name of showHeader before rayvn 0.7. |
| [**option**](#option) | Deprecated: the name of showOption before rayvn 0.7. |
| [**printList**](#printlist) | Deprecated: the name of showList before rayvn 0.7. |
| [**printNumber**](#printnumber) | Deprecated: the name of padNumber before rayvn 0.7. |
{: .list-table}

### header()

Deprecated: the name of showHeader before rayvn 0.7. Use showHeader.

### option()

Deprecated: the name of showOption before rayvn 0.7. Use showOption.

### printList()

Deprecated: the name of showList before rayvn 0.7. Use showList.

### printNumber()

Deprecated: the name of padNumber before rayvn 0.7. Use padNumber.
