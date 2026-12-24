---
layout: default
title: "rayvn/secrets"
parent: "Scripting"
grand_parent: API Reference
nav_order: 6
---

# rayvn/secrets

System keychain credential storage.

## Functions

| | |
|---|---|
| [**secretStore**](#secretstore) | Store a secret in the system keychain (macOS Keychain or Linux secret-tool), replacing any there. |
| [**secretRetrieve**](#secretretrieve) | Retrieve a secret from the system keychain for the given service and account. |
| [**secretDelete**](#secretdelete) | Delete a secret from the system keychain. |
| [**secretExists**](#secretexists) | Return 0 if a secret that is not empty exists in the system keychain for the given service and account. |
{: .list-table}

### secretStore()

Store a secret in the system keychain (macOS Keychain or Linux secret-tool), replacing any there. It is never in the
arguments of a process, which other users can see. Fails if it cannot be stored: on macOS, that includes a secret of
more than about 4000 characters, or half that if it has any that are not printable ASCII.


*args*

| | |
|---|---|
| `service` *(string)* | Service name identifying the credential group. |
| `account` *(string)* | Account name (key) within the service. |
| `secret` *(string)* | Secret value to store. |
{: .args-table}

### secretRetrieve()

Retrieve a secret from the system keychain for the given service and account. Use captureSecret to
get it in a variable.


*args*

| | |
|---|---|
| `service` *(string)* | Service name identifying the credential group. |
| `account` *(string)* | The account name (key) within the service. |
{: .args-table}

*returns*

| | |
|---|---|
| `0` | the secret was output |
| `1` | there is no such secret |
| `2` | the keychain cannot be read, after a message that says why |
{: .args-table}

### secretDelete()

Delete a secret from the system keychain.


*args*

| | |
|---|---|
| `service` *(string)* | Service name identifying the credential group. |
| `account` *(string)* | Account name (key) within the service. |
{: .args-table}

### secretExists()

Return 0 if a secret that is not empty exists in the system keychain for the given service and account. Fails if the
keychain cannot be read.


*args*

| | |
|---|---|
| `service` *(string)* | Service name used to identify the credential group. |
| `account` *(string)* | Account name (key) within the service. |
{: .args-table}
