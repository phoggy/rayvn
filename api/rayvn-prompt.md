---
layout: default
title: "rayvn/prompt"
parent: "Scripting"
grand_parent: API Reference
nav_order: 3
---

# rayvn/prompt

Interactive user prompts.

## Functions

| | |
|---|---|
| [**request**](#request) | Read user input into a variable. |
| [**secureRequest**](#securerequest) | Read user input without echoing it to the terminal. |
| [**confirm**](#confirm) | Ask the user to confirm a side-by-side choice, e.g. 'yes' or 'no'. |
| [**choose**](#choose) | Choose from a list of options using the arrow keys. |
| [**countdown**](#countdown) | Count down before doing something, so that the user can read what is about to happen and stop it. |
| [**waitFor**](#waitfor) | Wait for something to happen, e.g. a file to appear, showing the time left (minutes and seconds) until it gives up, and letting the user stop waiting with ESC. |
{: .list-table}

### request()

Read user input into a variable.


*usage*

`request [-n] prompt resultVar [cancelOnEmpty] [timeout] [hide]`
{: .usage-signature}

| | |
|---|---|
| `-n` | Suppress trailing newline on completion. |
| `prompt` *(string)* | Displayed prompt text. |
| `resultVar` *(stringRef)* | Name of the variable to store the result in. |
| `cancelOnEmpty` *(bool)* | Cancel on empty input (default: true). |
| `timeout` *(int)* | Inactivity timeout in seconds (default: 30). Resets on each key press. |
| `hide` *(bool)* | Hide input (default: false). |
{: .usage-table}

*returns*

| | |
|---|---|
| `0` | success |
| `1` | empty input and cancelOnEmpty is true |
| `124` | timeout |
| `130` | user canceled (ESC) |
{: .args-table}

### secureRequest()

Read user input without echoing it to the terminal.


*usage*

`secureRequest [-n] prompt resultVar [cancelOnEmpty] [timeout]`
{: .usage-signature}

| | |
|---|---|
| `-n` | Suppress trailing newline on completion. |
| `prompt` *(string)* | Displayed prompt text. |
| `resultVar` *(stringRef)* | Name of the variable to store the input. |
| `cancelOnEmpty` *(bool)* | Whether to cancel on empty input (default: true). |
| `timeout` *(int)* | Inactivity timeout in seconds (default: 30). Resets on every key press. |
{: .usage-table}

*returns*

| | |
|---|---|
| `0` | success |
| `1` | empty input and cancelOnEmpty is true |
| `124` | timeout |
| `130` | user canceled (ESC pressed) |
{: .args-table}

### confirm()

Ask the user to confirm a side-by-side choice, e.g. 'yes' or 'no'.


*usage*

`confirm [-n] prompt answer1 answer2 resultVar [defaultAnswerTwo] [timeout]`
{: .usage-signature}

| | |
|---|---|
| `-n` | Suppress trailing newline on completion. |
| `prompt` *(string)* | Displayed prompt text. |
| `answer1` *(string)* | First choice label. |
| `answer2` *(string)* | Second choice label. |
| `resultVar` *(stringRef)* | Name of var to receive the selected choice index. |
| `defaultAnswerTwo` *(bool)* | When true, answer2 is selected initially (default: false). |
| `timeout` *(int)* | Inactivity timeout in seconds (default: 30). Resets on every key press. |
{: .usage-table}

*notes*


For destructive actions, consider defaulting to the safer choice: either put the negative answer first, or
pass true for defaultAnswerTwo.


*returns*

| | |
|---|---|
| `0` | success |
| `124` | timeout |
| `130` | user canceled (ESC pressed) |
{: .args-table}

### choose()

Choose from a list of options using the arrow keys.


*usage*

`choose [-n] prompt choicesVar resultVar [addSeparator] [startIndex] [numberChoices] [maxVisible] [timeout] [showResult]`
{: .usage-signature}

| | |
|---|---|
| `-n` | Suppress trailing newline on completion. |
| `prompt` *(string)* | Displayed prompt text. |
| `choicesVar` *(arrayRef)* | Name of the array var containing choices. |
| `resultVar` *(stringRef)* | Name of the var to store the selected choice index. |
| `addSeparator` *(bool)* | Add a blank line between items (default: false). |
| `startIndex` *(int)* | Index of the initially selected item (default: 0). |
| `numberChoices` *(int)* | When or if to number the choices: > 0 = always; < 0 = only if 1 or more items are off-screen; 0 = never (default: 0). |
| `maxVisible` *(int)* | Max items to display. 0 = fill terminal rows; < 0 = clear screen then fill (default: 0). |
| `timeout` *(int)* | Inactivity timeout in seconds (default: 30). Resets on any keypress. |
| `showResult` *(bool)* | Write the selected item after the prompt before returning (default: true). |
{: .usage-table}

*returns*

| | |
|---|---|
| `0` | success |
| `124` | timeout (inactivity) |
| `130` | user canceled (ESC pressed) |
{: .args-table}

*example*

```bash
local choices=("Apple" "Banana" "Cherry")
local chosenIndex
choose "Pick a fruit:" choices chosenIndex
echo "You picked index: ${chosenIndex}"
```

### countdown()

Count down before doing something, so that the user can read what is about to happen and stop it: Enter goes ahead
at once, ESC cancels, and when the count reaches zero it goes ahead. Use it rather than asking, when running the
command was itself the request (e.g. a page about to open in a browser), but the user should see what was shown
first.


*usage*

`countdown [-n] prompt [seconds] [doneLabel]`
{: .usage-signature}

| | |
|---|---|
| `-n` | Suppress trailing newline on completion. |
| `prompt` *(string)* | Displayed prompt text: what is about to happen, e.g. 'Opening the page in your browser'. |
| `seconds` *(int)* | Seconds to count down from (default: 10); shown in days, hours or minutes when large enough (see waitFor). |
| `doneLabel` *(string)* | Shown after the prompt in place of the count when it goes ahead (default: 'now'). |
{: .usage-table}

*returns*

| | |
|---|---|
| `0` | go ahead (Enter, or the count reached zero) |
| `130` | user canceled (ESC pressed) |
{: .args-table}

*example*

```bash
countdown "Opening the page in your browser" || return 0
openUrl "${url}"
```

### waitFor()

Wait for something to happen, e.g. a file to appear, showing the time left (minutes and seconds) until it gives up,
and letting the user stop waiting with ESC. Like countdown, but it ends when a check succeeds, and running out of
time is a timeout. Enter does nothing.


*usage*

`waitFor [-n] prompt seconds doneLabel checkFunction [...]`
{: .usage-signature}

| | |
|---|---|
| `-n` | Suppress trailing newline on completion. |
| `prompt` *(string)* | Displayed prompt text: what is awaited, e.g. 'Waiting for your key info'. |
| `seconds` *(int)* | Seconds to wait before giving up. The time left is shown as seconds (45s), or minutes, hours and days when the wait is long enough for them (1:30, 2:00:00, 3d 04:00:00), in the same form throughout. |
| `doneLabel` *(string)* | Shown after the prompt in place of the time left when the check succeeds, e.g. '✔'. |
| `checkFunction` *(fnRef)* | Function called about twice a second, with the remaining args, until it succeeds. It must return at once, and runs in the caller's shell, so it can set the caller's variables (e.g. through a nameref arg). It should not both set an INT trap and show a prompt: a ctrl-c while that prompt draws a long list may then be ignored, and must be pressed again. |
| `[...]` *(string)* | Arguments for checkFunction. |
{: .usage-table}

*returns*

| | |
|---|---|
| `0` | the check succeeded |
| `124` | timeout: the time ran out first |
| `130` | user canceled (ESC pressed) |
{: .args-table}

*example*

```bash
local file=''
waitFor "Waiting for the download" 600 '✔' findDownload "${dir}" file || return 1
echo "Downloaded ${file}"
```
