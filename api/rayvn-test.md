---
layout: default
title: "rayvn/test"
parent: "Testing"
grand_parent: API Reference
nav_order: 12
---

# rayvn/test

Test assertions.

| | |
|---|---|
| [**Assert Functions**](#assert-functions) | 26 functions |
| [**Path Functions**](#path-functions) | 8 functions |
| [**Tty Capture Functions**](#tty-capture-functions) | 8 functions |
| [**Input Simulation Functions**](#input-simulation-functions) | 2 functions |
{: .list-table}

## Assert Functions

| | |
|---|---|
| [**assertNotInFile**](#assertnotinfile) | Fail if a grep pattern is found in a file, or if the file does not exist or cannot be searched. |
| [**assertInFile**](#assertinfile) | Fail if a grep pattern is not found in a file. |
| [**assertEqual**](#assertequal) | Fails with a message if two strings are not equal. |
| [**assertNotEqual**](#assertnotequal) | Fails with a message if two strings are equal. |
| [**assertEqualStripped**](#assertequalstripped) | Fail if expected does not equal actual after stripping ANSI escape codes from actual. |
| [**assertEqualEscapeCodes**](#assertequalescapecodes) | Assert two strings are equal, printing both with cat -v (escape codes visible) on failure. |
| [**assertTrue**](#asserttrue) | Fail with msg if a command exits non-zero. |
| [**assertFalse**](#assertfalse) | Fail with msg if a command exits zero. |
| [**assertContains**](#assertcontains) | Fail if actual does not contain expected as a substring. |
| [**assertInRange**](#assertinrange) | Fail if a value is not an integer within the inclusive range [min, max]. |
| [**assertEqualIgnoreCase**](#assertequalignorecase) | Fail if two strings are not equal, ignoring case. |
| [**assertNotInPath**](#assertnotinpath) | Fails if an executable is found in PATH. |
| [**assertInPath**](#assertinpath) | Fail if an executable is not found in PATH, or optionally at an unexpected path. |
| [**assertFunctionIsNotDefined**](#assertfunctionisnotdefined) | Fail if a function with the given name is currently defined. |
| [**assertVarIsNotDefined**](#assertvarisnotdefined) | Fail if a variable with the given name is currently defined. |
| [**assertFunctionIsDefined**](#assertfunctionisdefined) | Fail if a function with the given name is not currently defined. |
| [**assertVarIsDefined**](#assertvarisdefined) | Fail if a variable with the given name is not currently defined. |
| [**assertVarType**](#assertvartype) | Fail if a variable's declare flags do not match the expected set (order-independent). |
| [**assertVarEquals**](#assertvarequals) | Fail if a named variable's value does not equal the expected string. |
| [**assertVarContains**](#assertvarcontains) | Fail if the variable named varName does not contain expected as a substring. |
| [**assertArrayEquals**](#assertarrayequals) | Fail if an indexed array's contents do not exactly match the expected values. |
| [**assertHashTableIsDefined**](#asserthashtableisdefined) | Fail if a variable is not defined as an associative array (hash table). |
| [**assertHashTableIsNotDefined**](#asserthashtableisnotdefined) | Fail if an associative array variable is currently defined. |
| [**assertHashKeyIsDefined**](#asserthashkeyisdefined) | Fail if a key is not present in an associative array. |
| [**assertHashKeyIsNotDefined**](#asserthashkeyisnotdefined) | Fail if a key is present in an associative array. |
| [**assertHashValue**](#asserthashvalue) | Fail if the value at a key in an associative array does not equal the expected value, or if the array or key is not defined. |
{: .list-table}

### assertNotInFile()

Fail if a grep pattern is found in a file, or if the file does not exist or cannot be searched.


*args*

| | |
|---|---|
| `match` *(string)* | Pattern to search for. |
| `file` *(file)* | Path to the file to search. |
{: .args-table}

### assertInFile()

Fail if a grep pattern is not found in a file.


*args*

| | |
|---|---|
| `match` *(string)* | Pattern to search for. |
| `file` *(string)* | Path to the file to search. |
{: .args-table}

### assertEqual()

Fails with a message if two strings are not equal.


*args*

| | |
|---|---|
| `expected` *(string)* | Expected value. |
| `actual` *(string)* | Actual value. |
| `message` *(string)* | Optional custom failure message. |
{: .args-table}

### assertNotEqual()

Fails with a message if two strings are equal.


*args*

| | |
|---|---|
| `unexpected` *(string)* | Value that actual should not equal. |
| `actual` *(string)* | Actual value. |
| `message` *(string)* | Optional custom failure message. |
{: .args-table}

### assertEqualStripped()

Fail if expected does not equal actual after stripping ANSI escape codes from actual.


*args*

| | |
|---|---|
| `expected` *(string)* | Expected plain-text value. |
| `actual` *(string)* | Value to compare; ANSI codes are stripped before comparison. |
| `msg` *(string)* | Optional failure message. |
{: .args-table}

### assertEqualEscapeCodes()

Assert two strings are equal, printing both with cat -v (escape codes visible) on failure.


*args*

| | |
|---|---|
| `expected` *(string)* | Expected value (may contain escape codes). |
| `actual` *(string)* | Actual value to compare. |
| `msg` *(string)* | Failure message; defaults to "assertEqualEscapeCodes failed". |
{: .args-table}

### assertTrue()

Fail with msg if a command exits non-zero.


*args*

| | |
|---|---|
| `msg` *(string)* | Failure message to display. |
| `@` | Command and arguments to execute. |
{: .args-table}

### assertFalse()

Fail with msg if a command exits zero.


*args*

| | |
|---|---|
| `msg` *(string)* | Message to display on failure. |
| `cmd` *(string)* | Command and arguments to execute. |
{: .args-table}

### assertContains()

Fail if actual does not contain expected as a substring.


*args*

| | |
|---|---|
| `expected` *(string)* | Substring that must be present in actual. |
| `actual` *(string)* | Value to search within. |
| `msg` *(string)* | Optional custom failure message. |
{: .args-table}

### assertInRange()

Fail if a value is not an integer within the inclusive range [min, max].


*args*

| | |
|---|---|
| `value` *(int)* | Value to check. |
| `min` *(int)* | Minimum allowed value (inclusive). |
| `max` *(int)* | Maximum allowed value (inclusive). |
| `msg` *(string)* | Optional custom failure message. |
{: .args-table}

### assertEqualIgnoreCase()

Fail if two strings are not equal, ignoring case.

### assertNotInPath()

Fails if an executable is found in PATH.

### assertInPath()

Fail if an executable is not found in PATH, or optionally at an unexpected path.


*args*

| | |
|---|---|
| `executable` *(string)* | Name of the command that must be in PATH. |
| `expectedPath` *(string)* | Expected path; checked against both the found path and its realpath to account for symlinks. |
{: .args-table}

### assertFunctionIsNotDefined()

Fail if a function with the given name is currently defined.


*args*

| | |
|---|---|
| `name` *(string)* | Name of the function that must not be defined. |
{: .args-table}

### assertVarIsNotDefined()

Fail if a variable with the given name is currently defined.


*args*

| | |
|---|---|
| `name` *(string)* | Variable name that must not be defined. |
{: .args-table}

### assertFunctionIsDefined()

Fail if a function with the given name is not currently defined.


*args*

| | |
|---|---|
| `name` *(string)* | Name of the function that must be defined. |
{: .args-table}

### assertVarIsDefined()

Fail if a variable with the given name is not currently defined.


*args*

| | |
|---|---|
| `name` *(string)* | Name of the variable to check. |
{: .args-table}

### assertVarType()

Fail if a variable's declare flags do not match the expected set (order-independent).


*args*

| | |
|---|---|
| `varName` *(stringRef)* | Name of the variable to inspect. |
| `expectedFlags` *(string)* | Expected declare flags as a string (e.g. "ir", "r", "arx", "A"). |
{: .args-table}

### assertVarEquals()

Fail if a named variable's value does not equal the expected string.


*args*

| | |
|---|---|
| `varName` *(stringRef)* | The name of the variable to check. |
| `expected` *(string)* | The expected string value. |
{: .args-table}

### assertVarContains()

Fail if the variable named varName does not contain expected as a substring.


*args*

| | |
|---|---|
| `varName` *(stringRef)* | Name of the variable to check. |
| `expected` *(string)* | Substring that must be present in the variable's value. |
{: .args-table}

### assertArrayEquals()

Fail if an indexed array's contents do not exactly match the expected values.


*args*

| | |
|---|---|
| `varName` *(arrayRef)* | Name of the indexed array variable to check. |
| `expected` *(string)* | Remaining args are the expected element values in order. |
{: .args-table}

### assertHashTableIsDefined()

Fail if a variable is not defined as an associative array (hash table).


*args*

| | |
|---|---|
| `varName` *(mapRef)* | Name of the variable that must be a defined associative array. |
{: .args-table}

### assertHashTableIsNotDefined()

Fail if an associative array variable is currently defined.


*args*

| | |
|---|---|
| `varName` *(mapRef)* | Name of the variable that must not be defined. |
{: .args-table}

### assertHashKeyIsDefined()

Fail if a key is not present in an associative array.


*args*

| | |
|---|---|
| `varName` *(mapRef)* | Name of the associative array variable. |
| `keyName` *(string)* | Key that must be defined in the array. |
{: .args-table}

### assertHashKeyIsNotDefined()

Fail if a key is present in an associative array.


*args*

| | |
|---|---|
| `varName` *(mapRef)* | Name of the associative array variable. |
| `keyName` *(string)* | Key that must NOT be defined in the array. |
{: .args-table}

### assertHashValue()

Fail if the value at a key in an associative array does not equal the expected value, or if the array or key is not
defined.


*args*

| | |
|---|---|
| `varName` *(mapRef)* | Name of the associative array variable. |
| `keyName` *(string)* | Key to look up. |
| `expectedValue` *(string)* | Expected value at that key. |
{: .args-table}

## Path Functions

| | |
|---|---|
| [**prependPath**](#prependpath) | Prepend a directory to a PATH-style variable, removing any existing occurrence first. |
| [**appendPath**](#appendpath) | Append a directory to a PATH-style variable, removing any existing occurrence first. |
| [**removePath**](#removepath) | Remove all occurrences of a directory from a colon-separated path variable. |
| [**printPath**](#printpath) | Print a PATH-style variable with each directory on its own numbered line. |
| [**addRayvnProject**](#addrayvnproject) | Register a rayvn project by name and root directory, resolving symlinks via realpath. |
| [**removeRayvnProject**](#removerayvnproject) | Unregister a project previously added with `addRayvnProject()`. |
| [**requireAndAssertFailureContains**](#requireandassertfailurecontains) | Require a library and assert the failure message contains an expected substring. |
| [**benchmark**](#benchmark) | Run a function N times and print timing results including ops/sec. |
{: .list-table}

### prependPath()

Prepend a directory to a PATH-style variable, removing any existing occurrence first.


*args*

| | |
|---|---|
| `path` *(string)* | Name of the directory to prepend. |
| `pathVariable` *(string)* | Name of the colon-separated path variable (default: PATH). |
{: .args-table}

### appendPath()

Append a directory to a PATH-style variable, removing any existing occurrence first.


*args*

| | |
|---|---|
| `path` *(string)* | Name of directory to append. |
| `pathVariable` *(string)* | Name of the colon-separated path variable (default: PATH). |
{: .args-table}

### removePath()

Remove all occurrences of a directory from a colon-separated path variable.


*args*

| | |
|---|---|
| `removePath` *(string)* | Directory path to remove. |
| `pathVariable` *(string)* | Name of the path variable to modify (default: PATH). [R/W] |
{: .args-table}

### printPath()

Print a PATH-style variable with each directory on its own numbered line.


*args*

| | |
|---|---|
| `pathVariable` *(string)* | Name of the colon-separated path variable to display (default: PATH). |
{: .args-table}

### addRayvnProject()

Register a rayvn project by name and root directory, resolving symlinks via realpath.


*args*

| | |
|---|---|
| `projectName` *(string)* | Name to register the project under. |
| `projectRoot` *(string)* | Path to the project root directory (resolved to real path). |
{: .args-table}

*returns*

| | |
|---|---|
| `0` | project successfully registered |
| `1` | project already registered with the same root (no-op) |
{: .args-table}

### removeRayvnProject()

Unregister a project previously added with `addRayvnProject()`.


*args*

| | |
|---|---|
| `projectName` *(string)* | Name of the project to remove. |
{: .args-table}

### requireAndAssertFailureContains()

Require a library and assert the failure message contains an expected substring.


*args*

| | |
|---|---|
| `library` *(string)* | Path to require (e.g. 'rayvn/core'). |
| `expected` *(string)* | Substring that must appear in the captured failure message. |
{: .args-table}

### benchmark()

Run a function N times and print timing results including ops/sec.


*args*

| | |
|---|---|
| `functionName` *(string)* | Name of the function to benchmark. |
| `iterations` *(int)* | Number of times to call the function. |
| `testCase` *(string)* | Label printed in the results line. |
| `[...]` *(string)* | Optional arguments passed to the function on each invocation. |
{: .args-table}

## Tty Capture Functions

| | |
|---|---|
| [**startTtyCapture**](#startttycapture) | Begin capturing terminal UI output to a temp file. |
| [**stopTtyCapture**](#stopttycapture) | Stop capturing and restore terminal UI output to the original terminal device. |
| [**clearTtyCapture**](#clearttycapture) | Clear the tty capture file content without stopping capture. |
| [**getTtyOutput**](#getttyoutput) | Return raw tty capture content including all ANSI escape sequences. |
| [**getTtyText**](#getttytext) | Return tty capture content with all ANSI escape sequences stripped. |
| [**assertTtyRawContains**](#assertttyrawcontains) | Fail if raw (ANSI-encoded) tty capture content does not contain expected as a substring. |
| [**assertTtyContains**](#assertttycontains) | Fail if captured tty text does not contain expected as a substring. |
| [**assertTtyNotContains**](#assertttynotcontains) | Fail if captured tty text contains expected as a substring. |
{: .list-table}

### startTtyCapture()

Begin capturing terminal UI output to a temp file. Access captured output via
`getTtyOutput()` or `getTtyText()`. Pair with `stopTtyCapture()` to restore.

### stopTtyCapture()

Stop capturing and restore terminal UI output to the original terminal device.

### clearTtyCapture()

Clear the tty capture file content without stopping capture.

### getTtyOutput()

Return raw tty capture content including all ANSI escape sequences.

### getTtyText()

Return tty capture content with all ANSI escape sequences stripped.

### assertTtyRawContains()

Fail if raw (ANSI-encoded) tty capture content does not contain expected as a substring.
Use this to assert on escape sequences directly. Use assertTtyContains for visible text.


*args*

| | |
|---|---|
| `expected` *(string)* | Substring that must be present in raw tty output (e.g. $'\e[?25l'). |
| `msg` *(string)* | Optional failure message. |
{: .args-table}

### assertTtyContains()

Fail if captured tty text does not contain expected as a substring.


*args*

| | |
|---|---|
| `expected` *(string)* | Substring that must be present in tty output. |
| `msg` *(string)* | Optional failure message. |
{: .args-table}

### assertTtyNotContains()

Fail if captured tty text contains expected as a substring.


*args*

| | |
|---|---|
| `expected` *(string)* | Substring that must NOT be present in tty output. |
| `msg` *(string)* | Optional failure message. |
{: .args-table}

## Input Simulation Functions

| | |
|---|---|
| [**startInputSimulation**](#startinputsimulation) | Begin simulating user input from a string. |
| [**stopInputSimulation**](#stopinputsimulation) | Stop simulating user input and restore stdinFd to the real stdin. |
{: .list-table}

### startInputSimulation()

Begin simulating user input from a string. Redirects stdinFd to a temp file
containing the given input so prompt functions read from it instead of the
terminal. Pair with `stopInputSimulation()` to restore.


*args*

| | |
|---|---|
| `input` *(string)* | The simulated input (e.g. "y" for a confirm, "2" for a choice). |
{: .args-table}

### stopInputSimulation()

Stop simulating user input and restore stdinFd to the real stdin.
