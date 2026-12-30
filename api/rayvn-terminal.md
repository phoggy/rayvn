---
layout: default
title: "rayvn/terminal"
parent: "Scripting"
grand_parent: API Reference
nav_order: 4
---

# rayvn/terminal

Cursor control and terminal output.

## Functions

| | |
|---|---|
| [**cursorHide**](#cursorhide) | Hide the terminal cursor. |
| [**cursorShow**](#cursorshow) | Show the terminal cursor. |
| [**terminalSize**](#terminalsize) | Read the current terminal size. |
| [**withTerminal**](#withterminal) | Run a command that asks for input at the terminal, or shows something there, so that it works even when the program's output is redirected (e.g. 'program > file'). |
| [**cursorPosition**](#cursorposition) | Read the current cursor position. |
| [**cursorSave**](#cursorsave) | Save the current cursor position. |
| [**cursorRestore**](#cursorrestore) | Restore the cursor to the position saved by `cursorSave()`. |
| [**cursorUp**](#cursorup) | Move the cursor up N rows (default: 1). |
| [**cursorUpToLineStart**](#cursoruptolinestart) | Move cursor up N rows and back to line start (default: 1). |
| [**cursorUpToColumn**](#cursoruptocolumn) | Move the cursor up N rows and place it at a 1-based column. |
| [**cursorDown**](#cursordown) | Move the cursor down by the given number of rows (default: 1). |
| [**cursorDownToLineStart**](#cursordowntolinestart) | Move the cursor down N rows and to the start of the line (default: 1). |
| [**cursorDownToColumn**](#cursordowntocolumn) | Move the cursor down N rows then to a 1-based column position. |
| [**cursorTo**](#cursorto) | Move the cursor to an absolute terminal position. |
| [**cursorToColumn**](#cursortocolumn) | Move the cursor to an absolute 1-based column on the current row. |
| [**cursorToLineStart**](#cursortolinestart) | Move the cursor to column 1 of the current row. |
| [**cursorToColumnAndEraseToEndOfLine**](#cursortocolumnanderasetoendofline) | Move cursor to column N (1-based) and erase to end of line. |
| [**cursorUpOneAndEraseLine**](#cursoruponeanderaseline) | Move the cursor up one row and erase the entire line. |
| [**cursorDownOneAndEraseLine**](#cursordownoneanderaseline) | Move the cursor down one row and erase the entire line. |
| [**eraseToEndOfLine**](#erasetoendofline) | Erase from the cursor position to the end of the current line. |
| [**eraseCurrentLine**](#erasecurrentline) | Erase the entire current line and move the cursor to column 1. |
| [**enterAlternateScreen**](#enteralternatescreen) | Switch to the terminal's alternate screen, as less and vim do, clear it and move the cursor to the top-left. |
| [**leaveAlternateScreen**](#leavealternatescreen) | Leave the alternate screen (see enterAlternateScreen), putting back the screen and the cursor as they were. |
| [**clearTerminal**](#clearterminal) | Clear the entire terminal and move the cursor to the top-left. |
| [**reserveRows**](#reserverows) | Scroll the terminal to ensure requiredRows are available below the cursor, adjusting the cursor position to account for any scrolling that occurred. |
{: .list-table}

### cursorHide()

Hide the terminal cursor.

### cursorShow()

Show the terminal cursor.

### terminalSize()

Read the current terminal size.


*args*

| | |
|---|---|
| `rowsVarRef` *(stringRef)* | Receives the 1-based row size. |
| `colsVarRef` *(stringRef)* | Receives the 1-based column size. |
{: .args-table}

*example*

```bash
terminalSize rows cols
echo "Terminal is ${rows} rows by ${cols} columns"
```

### withTerminal()

Run a command that asks for input at the terminal, or shows something there, so that it works even when the program's
output is redirected (e.g. 'program > file'). While it runs, this library's functions, and output sent to `${ttyFd}`,
use the terminal rather than being discarded. If there is no terminal, only runs the command. The prompts in
'rayvn/prompt' do this themselves.


*args*

| | |
|---|---|
| `command` *(string)* | The command, usually a function, to run in this shell. |
| `[arg...]` | Its arguments. |
{: .args-table}

*notes*


Returns the command's status.

### cursorPosition()

Read the current cursor position. Fails if the terminal does not reply within about 5 seconds, or is gone.


*args*

| | |
|---|---|
| `rowVarRef` *(stringRef)* | Receives the 1-based row number. |
| `colVarRef` *(stringRef)* | Receives the 1-based column number. |
{: .args-table}

*env vars*

| | |
|---|---|
| `RAYVN_CURSOR_ROW` | If set, the terminal is not asked: the row is this value, and the column 1. For recordings. |
{: .args-table}

*notes*


Keys typed before the terminal replies are read and dropped, except when a prompt in rayvn/prompt calls this.


*example*

```bash
local row col
cursorPosition row col
echo "Cursor is at row $row, col $col"
```

### cursorSave()

Save the current cursor position. Note: save/restore does not work correctly if scrolling
occurs between the save and restore; use `reserveRows()` first to prevent scrolling.

### cursorRestore()

Restore the cursor to the position saved by `cursorSave()`.

### cursorUp()

Move the cursor up N rows (default: 1).

### cursorUpToLineStart()

Move cursor up N rows and back to line start (default: 1).

### cursorUpToColumn()

Move the cursor up N rows and place it at a 1-based column.


*args*

| | |
|---|---|
| `rows` *(int)* | Number of rows to move up. |
| `col` *(int)* | 1-based column to move to. |
{: .args-table}

### cursorDown()

Move the cursor down by the given number of rows (default: 1).

### cursorDownToLineStart()

Move the cursor down N rows and to the start of the line (default: 1).

### cursorDownToColumn()

Move the cursor down N rows then to a 1-based column position.


*args*

| | |
|---|---|
| `rows` *(int)* | Number of rows to move down. |
| `col` *(int)* | 1-based column to place the cursor at. |
{: .args-table}

### cursorTo()

Move the cursor to an absolute terminal position.


*args*

| | |
|---|---|
| `row` *(int)* | 1-based row to move to. |
| `col` *(int)* | 1-based column to move to (default: 0). |
{: .args-table}

### cursorToColumn()

Move the cursor to an absolute 1-based column on the current row.

### cursorToLineStart()

Move the cursor to column 1 of the current row.

### cursorToColumnAndEraseToEndOfLine()

Move cursor to column N (1-based) and erase to end of line.

### cursorUpOneAndEraseLine()

Move the cursor up one row and erase the entire line.

### cursorDownOneAndEraseLine()

Move the cursor down one row and erase the entire line.

### eraseToEndOfLine()

Erase from the cursor position to the end of the current line.

### eraseCurrentLine()

Erase the entire current line and move the cursor to column 1.

### enterAlternateScreen()

Switch to the terminal's alternate screen, as less and vim do, clear it and move the cursor to the top-left. What is
shown there never goes into the scrollback, and leaveAlternateScreen puts the screen back as it was: e.g. to show
something sensitive only for as long as it is needed. If the program exits first, the screen is put back then.
Where the terminal has no alternate screen (e.g. GNU screen, by default), what is shown is erased instead, so show no
more than fits: what scrolls off the top would stay in the scrollback. Does nothing when not interactive.

### leaveAlternateScreen()

Leave the alternate screen (see enterAlternateScreen), putting back the screen and the cursor as they were. Does
nothing if it is not in use.

### clearTerminal()

Clear the entire terminal and move the cursor to the top-left.

### reserveRows()

Scroll the terminal to ensure requiredRows are available below the cursor,
adjusting the cursor position to account for any scrolling that occurred.


*args*

| | |
|---|---|
| `requiredRows` *(int)* | Rows needed below the cursor (default: 2). |
{: .args-table}
