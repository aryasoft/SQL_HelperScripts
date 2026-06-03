# SQL Helper Scripts

A collection of useful SQL scripts and utilities for database administration, monitoring, and development across different database management systems.

This repository is organized by database platform. Each directory contains scripts specifically tailored for that RDBMS.

## Supported Platforms

### [SQL Server](./SQL%20Server/)
Contains scripts for Microsoft SQL Server.
- **`sp_ServerInfo`**: A comprehensive stored procedure to retrieve detailed server hardware configuration, memory allocation, and instance details. Useful for quickly building a server inventory.

For more details, see the [SQL Server Inventory README](./SQL%20Server/Inventory/README.md).

### [Oracle](./Oracle/)
Contains scripts for Oracle Database.
- **`sp_ServerInfo` (`sp_OracleServerInfo.sql`)**: A PL/SQL procedure that gathers and formats critical Oracle instance information (version, uptime, memory, CPU, DB size) using `DBMS_OUTPUT`.

## Usage

Navigate to the respective directory for the database system you are working with to find the scripts and detailed usage instructions.
