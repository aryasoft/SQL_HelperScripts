# SQL Helper Scripts

A collection of useful SQL scripts and utilities for database administration and development.

## SQL Server

This directory contains helper scripts specifically designed for Microsoft SQL Server.

### Available Scripts

#### 1. `sp_ServerInfo` (`SQL Server/sp_ServerInfoWithHelperFunctions.sql`)
This script creates a comprehensive stored procedure `sp_ServerInfo` along with necessary helper functions (`fn_format_number`, `fn_friendly_age`, `fn_friendly_size`, `fn_friendly_time`) to retrieve detailed information about your SQL Server instance, including:
- Server hardware configuration (CPU, Memory, Core count, NUMA nodes)
- SQL Server version, edition, and update level
- Memory allocation (Min/Max, Physical, Virtual)
- Service accounts, SQL Server Agent status, and uptime
- Database counts and total sizes

**Usage:**
First, execute the `sp_ServerInfoWithHelperFunctions.sql` script in the `master` database. This will create the necessary objects in the `master` database. 

Then, retrieve the server information with the following command:
```sql
USE [master]
GO 
EXEC master.dbo.sp_ServerInfo;
```
> **Note:** This script works on an instance basis. You can easily build a server inventory by running this across multiple instances and pasting the output rows into an Excel spreadsheet line by line.


**Cleanup (Drop Objects):**
If you need to remove the procedure and its helper functions, use the following code:
```sql
USE [master]
GO 
DROP FUNCTION [dbo].[fn_format_number];
DROP FUNCTION [dbo].[fn_friendly_age];
DROP FUNCTION [dbo].[fn_friendly_size];
DROP FUNCTION [dbo].[fn_friendly_time];
DROP PROCEDURE [dbo].[sp_ServerInfo];
```

#### 2. `createDistinctQueryBasedOnIndex` (`SQL Server/createDistinctQueryBasedOnIndex.sql`)
A utility function that generates a dynamic SQL `SELECT` statement based on the columns of a specified index. This is useful for quickly constructing a query to retrieve distinct values of an index without manually typing out the column names.

**Parameters:**
- `@schemaName` (nvarchar) - Schema of the table
- `@tableName` (nvarchar) - Table name
- `@indexName` (nvarchar) - Index name

**Usage:**
```sql
SELECT dbo.createDistinctQueryBasedOnIndex('dbo', 'YourTableName', 'YourIndexName');
```
