---
layout: default
title: "rayvn/typist"
parent: "Internals"
grand_parent: API Reference
nav_order: 22
---

# rayvn/typist

Typing jitter model (log-normal distribution approximation).

> **Internal:** this library is part of rayvn's own implementation. Its functions are not meant to be called from your scripts, and may change in any release.

## Functions

| | |
|---|---|
| [**typist**](#typist) | Type TEXT in realtime on the terminal at WPM words per minute with human-like jitter. |
| [**typistDelays**](#typistdelays) | Collect simulated typing delays, in seconds. |
{: .list-table}

### typist()

Type TEXT in realtime on the terminal at WPM words per minute with human-like jitter.


*args*

| | |
|---|---|
| `wpm` *(int)* | Typing speed in words per minute. |
| `text` *(string)* | The text to type. |
{: .args-table}

*example*

```bash
typist 120 "The quick brown fox jumps over the lazy dog."
```

### typistDelays()

Collect simulated typing delays, in seconds.


*args*

| | |
|---|---|
| `wpm` *(int)* | Typing speed in words per minute. |
| `text` *(string)* | The text to simulate typing for. |
| `resultArrayVar` *(arrayRef)* | The result array var name. |
{: .args-table}
