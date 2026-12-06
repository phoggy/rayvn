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
| [**secretStore**](#secretstore) | Store a secret in the system keychain (macOS Keychain or Linux secret-tool). |
| [**secretRetrieve**](#secretretrieve) | Retrieve a secret from the system keychain for the given service and account. |
| [**secretDelete**](#secretdelete) | Delete a secret from the system keychain. |
| [**secretExists**](#secretexists) | Return 0 if a secret exists in the system keychain for the given service and account. |
{: .list-table}

### secretStore()

Store a secret in the system keychain (macOS Keychain or Linux secret-tool).


*args*

| | |
|---|---|
| `service` *(string)* | Service name identifying the credential group. |
| `account` *(string)* | Account name (key) within the service. |
| `secret` *(string)* | Secret value to store. |
{: .args-table}

### secretRetrieve()

Retrieve a secret from the system keychain for the given service and account.


*args*

| | |
|---|---|
| `service` *(string)* | Service name identifying the credential group. |
| `account` *(string)* | The account name (key) within the service. |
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

Return 0 if a secret exists in the system keychain for the given service and account.


*args*

| | |
|---|---|
| `service` *(string)* | Service name used to identify the credential group. |
| `account` *(string)* | Account name (key) within the service. |
{: .args-table}
