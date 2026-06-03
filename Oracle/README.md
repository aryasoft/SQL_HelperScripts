# Oracle Inventory Scripts

A collection of useful PL/SQL scripts and utilities for Oracle Database administration and monitoring.

## Available Scripts

### 1. `sp_ServerInfo` (`sp_OracleServerInfo.sql`)
This script creates a PL/SQL stored procedure `sp_ServerInfo` and several helper functions (`fn_format_number`, `fn_friendly_size`, `fn_friendly_age`) that gather and output critical Oracle server and instance information using `DBMS_OUTPUT`. 

It retrieves details such as:
- Instance Name, Host Name, and Oracle Version
- Cluster (RAC) or Stand-alone configuration
- Server Uptime
- Physical Memory, SGA Max Size, and PGA Aggregate Target
- CPU Socket, Core, and Thread counts
- MaxDOP (Parallel Max Servers)
- Database Character Set and Sort settings
- User Schema Count and Total Database Size

> **Compatibility Note:** This script has been optimized to run on **Oracle 11g** and newer versions.

**Usage:**

Before executing the procedure, ensure that `SERVEROUTPUT` is enabled in your SQL client (e.g., SQL*Plus, SQL Developer) so you can see the results.

```sql
SET SERVEROUTPUT ON;

BEGIN
    sp_ServerInfo;
END;
/
```

**Cleanup (Drop Objects):**
If you wish to remove the created objects from your database schema, you can run the following commands:
```sql
DROP FUNCTION fn_format_number;
DROP FUNCTION fn_friendly_size;
DROP FUNCTION fn_friendly_age;
DROP PROCEDURE sp_ServerInfo;
```
