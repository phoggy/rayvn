---
layout: default
title: "rayvn/spinner"
parent: "Scripting"
grand_parent: API Reference
nav_order: 5
---

# rayvn/spinner

Terminal spinners.

## Functions

| | |
|---|---|
| [**spinnerTypes**](#spinnertypes) | Populates an array with the names of all available spinner types. |
| [**startSpinner**](#startspinner) | Start a spinner at the current cursor position, storing its assigned ID via nameref. |
| [**updateSpinner**](#updatespinner) | Replace the label of a spinner started with one (see startSpinner), in place. |
| [**stopSpinner**](#stopspinner) | Stop a spinner, optionally replacing it with the given text. |
| [**addSpinner**](#addspinner) | Add a spinner at a specific terminal position, storing its assigned id via nameref. |
| [**removeSpinner**](#removespinner) | Remove a spinner by id; prefer stopSpinner for typical use. |
{: .list-table}

### spinnerTypes()

Populates an array with the names of all available spinner types.


*args*

| | |
|---|---|
| `resultArray` *(arrayRef)* | Array to populate with spinner type names. |
{: .args-table}

*example*

```bash
local types
spinnerTypes types
echo "Available: ${types[*]}"
```

### startSpinner()

Start a spinner at the current cursor position, storing its assigned ID via nameref.


*args*

| | |
|---|---|
| `idVarName` *(stringRef)* | Name of var holding the spinner ID (from startSpinner). |
| `label` *(string)* | Optional text displayed before the spinner. |
| `type` *(string)* | Spinner type (default: 'star'). |
| `color` *(string)* | Color name (default: 'secondary'). |
{: .args-table}

*example*

```bash
local spinnerId
startSpinner spinnerId "Loading" dots primary
doWork
stopSpinner spinnerId "Done"
```

### updateSpinner()

Replace the label of a spinner started with one (see startSpinner), in place: the new label is drawn where the old
one began, with the spinner after it, and the rest of the line erased. Unlike stopping a spinner and starting
another, the cursor stays hidden, so nothing flashes. The label must fit on the line.


*args*

| | |
|---|---|
| `idVarName` *(stringRef)* | Name of var holding the spinner ID (from startSpinner). |
| `label` *(string)* | The new label. |
{: .args-table}

*example*

```bash
startSpinner spinnerId "Uploading"
for (( i = 1; i <= total; i++ )); do
    updateSpinner spinnerId "Uploading ${i} of ${total}"
    upload "${i}"
done
stopSpinner spinnerId "Uploaded ${total}"
```

### stopSpinner()

Stop a spinner, optionally replacing it with the given text.


*args*

| | |
|---|---|
| `idVarName` *(stringRef)* | Name of var holding the spinner ID (from startSpinner). |
| `replacement` *(string)* | Text to display in place of the spinner (default: space). |
{: .args-table}

*notes*


The -n flag suppresses the trailing newline, as in echo -n.


*example*

```bash
stopSpinner spinnerId "Done"
stopSpinner -n spinnerId
```

### addSpinner()

Add a spinner at a specific terminal position, storing its assigned id via nameref.


*args*

| | |
|---|---|
| `idRef` *(stringRef)* | Name of var to receive the spinner id. |
| `type` *(string)* | Spinner type. |
| `row` *(int)* | Terminal row (1-based). |
| `col` *(int)* | Terminal column (1-based). |
| `color` *(string)* | Color name for the spinner (default: 'secondary'). |
| `labelCol` *(int)* | Column its label starts at, so that updateSpinner can replace it (default: 0, no label). |
{: .args-table}

### removeSpinner()

Remove a spinner by id; prefer stopSpinner for typical use.


*args*

| | |
|---|---|
| `idVarName` *(stringRef)* | Name of var holding the spinner id (from addSpinner). |
| `replacement` *(string)* | Text to display in place of the spinner (default: space). |
| `newline` *(bool)* | Emit a newline after replacement (default: true). |
| `backup` *(int)* | Characters to back up before writing replacement (default: 0). |
{: .args-table}
