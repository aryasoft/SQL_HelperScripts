USE master
GO
/*CLEAN OBJECTS IF EXISTS*/
IF OBJECT_ID('dbo.fn_format_number', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_format_number]
GO
IF OBJECT_ID('dbo.fn_friendly_age', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_friendly_age]
GO
IF OBJECT_ID('dbo.fn_friendly_size', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_friendly_size]
GO
IF OBJECT_ID('dbo.fn_friendly_time', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_friendly_time]
GO
IF OBJECT_ID('dbo.fn_mask_value', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_mask_value]
GO
IF OBJECT_ID('dbo.sp_ServerInfo', 'P') IS NOT NULL DROP PROCEDURE [dbo].[sp_ServerInfo]
GO
IF OBJECT_ID('dbo.sp_DatabaseInfo', 'P') IS NOT NULL DROP PROCEDURE [dbo].[sp_DatabaseInfo]
GO
CREATE FUNCTION fn_format_number(
	@number		numeric(28, 8),
	@prec		tinyint)
RETURNS nvarchar(100)
AS

BEGIN
	DECLARE @out nvarchar(100), @offset int=(CASE WHEN @prec=0 THEN 0 ELSE @prec+1 END)

	SET @out=REVERSE(LTRIM(ISNULL(STR(@number, 20, @prec), '')))
	WHILE (@offset<LEN(@out)) BEGIN
		IF (SUBSTRING(@out, @offset, 1)!='.') BEGIN
			SET @out=LEFT(@out, @offset)+' '+SUBSTRING(@out, @offset+1, LEN(@out))
			SET @offset=@offset+1
		END
		SET @offset=@offset+3
	END
	SET @out=LTRIM(REVERSE(@out))
	IF (LEN(@out)<15)
		SET @out=NULLIF(RIGHT(REPLICATE(' ', 15+@prec)+@out, 15+@prec), '')

	RETURN @out
END
GO
CREATE FUNCTION fn_friendly_age (
	@from	datetime,
	@to	datetime)
RETURNS nvarchar(20)
AS

BEGIN
	DECLARE @age nvarchar(20)

	IF (@from IS NOT NULL AND @to IS NOT NULL)
		SET @age=(CASE
			WHEN DATEDIFF(ss, @from, @to)<1
			THEN '       '+STR(DATEDIFF(ms, @from, @to), 10, 0)+' ms.'

			WHEN DATEDIFF(ss, @from, @to)<180
			THEN '        '+STR(0.001*DATEDIFF(ms, @from, @to), 10, 1)+' s.'

			WHEN DATEDIFF(ss, @from, @to)<24*3600
			THEN '     '+SUBSTRING(CONVERT(nvarchar(20), DATEADD(ss, DATEDIFF(ss, @from, @to), 0), 120), 12, 8)

			WHEN DATEDIFF(dd, @from, @to)<3
			THEN STR(FLOOR(1.0*DATEDIFF(ss, @from, @to)/(3600*24)), 3, 0)+'d+'+
				SUBSTRING(CONVERT(nvarchar(20), DATEADD(ss, DATEDIFF(ss, @from, @to), 0), 120), 12, 5)+'  '

			ELSE STR(FLOOR(1.0*DATEDIFF(ss, @from, @to)/(3600*24)), 3, 0)+'d '+
				REPLICATE(' ', 5)+'  '
			END)

	RETURN @age
END
GO
CREATE FUNCTION fn_friendly_size (
	@bytes	bigint)
RETURNS nvarchar(20)
AS

BEGIN;
	DECLARE @size nvarchar(20), @k bigint=1024;

	IF (@bytes IS NOT NULL)
		SET @size=(CASE
			--WHEN @bytes<4*@k
			--THEN dbo.fn_format_number(1.0*@bytes, 0)+' B'

			WHEN @bytes<4*@k*@k
			THEN dbo.fn_format_number(1.0*@bytes/@k, 1)+' kB'

			WHEN @bytes<4*@k*@k*@k
			THEN dbo.fn_format_number(1.0*@bytes/@k/@k, 2)+' MB'

			WHEN @bytes<4*@k*@k*@k*@k
			THEN dbo.fn_format_number(1.0*@bytes/@k/@k/@k, 2)+' GB'

			ELSE dbo.fn_format_number(1.0*@bytes/@k/@k/@k/@k, 2)+' TB'
			END);

	RETURN @size;
END;
GO
CREATE FUNCTION [dbo].[fn_friendly_time] (
	@bytes	bigint)
RETURNS nvarchar(50)
AS

BEGIN;
--63000
	DECLARE @size nvarchar(50), @k bigint=60;

	 
		IF (@bytes IS NOT NULL)
		SET @bytes=@bytes*1.0/1000;--sec
		SET @size=(CASE
			--WHEN @bytes<4*@k
			--THEN dbo.fn_format_number(1.0*@bytes, 0)+' B'

			WHEN @bytes<@k
			THEN dbo.fn_format_number(1.0*@bytes, 1)+' sec'

			WHEN @bytes<@k*@k
			THEN dbo.fn_format_number(1.0*@bytes/@k, 1)+' min'

			WHEN @bytes<@k*@k*@k
			THEN dbo.fn_format_number(1.0*@bytes/@k/@k, 1)+' hour'

			ELSE dbo.fn_format_number(1.0*@bytes/@k/@k/@k/24, 1)+' day'
			END);
	RETURN @size;
END;
GO
CREATE FUNCTION fn_mask_value (
	@value	nvarchar(256),
	@kind	varchar(10))	-- 'host' | 'account' | 'ip'
RETURNS nvarchar(256)
AS

BEGIN;
	DECLARE @out nvarchar(256), @p int, @dom nvarchar(256), @usr nvarchar(256);

	IF (@value IS NULL OR LEN(@value)=0) RETURN @value;

	-- host: first 2 and last 2 characters stay visible: SQLPROD01 -> SQ****01
	-- (3-4 character names keep 1 + 1 characters, shorter names are fully masked)
	-- host\instance: only the host part is masked, the instance name stays
	IF (@kind='host') BEGIN;
		SET @p=CHARINDEX('\', @value);
		SET @dom=(CASE WHEN @p>0 THEN LEFT(@value, @p-1) ELSE @value END);
		SET @out=(CASE WHEN LEN(@dom)>=5 THEN LEFT(@dom, 2)+'****'+RIGHT(@dom, 2)
		               WHEN LEN(@dom)>=3 THEN LEFT(@dom, 1)+'****'+RIGHT(@dom, 1)
		               ELSE '****' END)+
			(CASE WHEN @p>0 THEN SUBSTRING(@value, @p, 256) ELSE '' END);
	END;

	-- account: DOMAIN\user -> DO****IN\us****er; built-in NT SERVICE / NT AUTHORITY accounts stay as they are
	IF (@kind='account') BEGIN;
		IF (@value LIKE 'NT SERVICE\%' OR @value LIKE 'NT AUTHORITY\%' OR @value='LocalSystem')
			SET @out=@value;
		ELSE BEGIN;
			SET @p=CHARINDEX('\', @value);
			SET @dom=(CASE WHEN @p>0 THEN LEFT(@value, @p-1) ELSE NULL END);
			SET @usr=(CASE WHEN @p>0 THEN SUBSTRING(@value, @p+1, 256) ELSE @value END);
			SET @out=ISNULL((CASE WHEN LEN(@dom)>=5 THEN LEFT(@dom, 2)+'****'+RIGHT(@dom, 2)
			                      WHEN LEN(@dom)>=3 THEN LEFT(@dom, 1)+'****'+RIGHT(@dom, 1)
			                      ELSE '****' END)+'\', '')+
				(CASE WHEN LEN(@usr)>=5 THEN LEFT(@usr, 2)+'****'+RIGHT(@usr, 2)
				      WHEN LEN(@usr)>=3 THEN LEFT(@usr, 1)+'****'+RIGHT(@usr, 1)
				      ELSE '****' END);
		END;
	END;

	-- ip: the last two octets stay visible: 192.168.10.25 -> xxx.xxx.10.25
	IF (@kind='ip') BEGIN;
		SET @p=CHARINDEX('.', @value, CHARINDEX('.', @value)+1);
		SET @out=(CASE WHEN CHARINDEX('.', @value)>0 AND @p>0 THEN 'xxx.xxx'+SUBSTRING(@value, @p, 256) ELSE '***' END);
	END;

	RETURN @out;
END;
GO
CREATE PROCEDURE sp_ServerInfo
	@MaskSensitive bit = 0,	-- 1: mask host names, IP addresses and service accounts
	@SampleSeconds smallint = 0,	-- >0: also sample batch requests/sec and transactions/sec for this many seconds (run at peak hours)
	@CleanupObjects bit = 0	-- 1: drop all objects created by this script after the result is returned
AS
DECLARE @sql nvarchar(max), @sql2 nvarchar(max), @sql3 nvarchar(max),
        @sql4 nvarchar(max), @name sysname, @virtual_machine_type int,
        @version nvarchar(4), @physical_memory bigint, @virtual_memory bigint,
        @gb bigint=1024*1024*1024, @mb bigint=1024*1024,
        @max_server_memory bigint, @min_server_memory bigint, @max_degree_of_parallelism tinyint;
 
    DECLARE @html nvarchar(MAX) = '' ,@ClearedS smallint=0, @TableQuery nvarchar(max)='';
    DECLARE @ifi nvarchar(3), @ips nvarchar(4000);
    SET @version=LEFT(CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(10)), 4);
    IF (@version LIKE '9%') SET @version=LEFT('0'+@version, 4);
    SELECT @max_server_memory=CAST([value] AS bigint)*1024*1024 FROM sys.configurations WHERE [name]='max server memory (MB)';
    SELECT @min_server_memory=CAST([value] AS bigint)*1024*1024 FROM sys.configurations WHERE [name]='min server memory (MB)';
    SELECT @max_degree_of_parallelism=CAST([value] AS tinyint)  FROM sys.configurations WHERE [name]='max degree of parallelism';
 
        ----------------------------------------------------------------------------------------------------------------
    -- CPU VISIABLE ONLINE CHECK
    ----------------------------------------------------------------------------------------------------------------
    DECLARE @OnlineCpuCount int,@LogicalCpuCount int, @AssignedCPUsInfo NVARCHAR(128) = '';
 
   
    SELECT @OnlineCpuCount = COUNT(*) FROM sys.dm_os_schedulers WHERE status = 'VISIBLE ONLINE';
    SELECT @LogicalCpuCount = cpu_count FROM sys.dm_os_sys_info;
     --@LogicalCpuCount AS 'ASSIGNED ONLINE CPU #', @OnlineCpuCount AS 'VISIBLE ONLINE CPU #',
    IF @OnlineCpuCount < @LogicalCpuCount
    BEGIN
        SET @AssignedCPUsInfo = 'You are not using all CPU assigned to O/S! If it is VM, review your VM configuration to make sure you are not maxout Socket';
    END
    ELSE
    BEGIN
        SET @AssignedCPUsInfo ='You are using all CPUs assigned to O/S. GOOD!';
    END
    ----------------------------------------------------------------------------------------------------------------
   IF (OBJECT_ID('tempdb..#dm_server_services')) IS NOT NULL DROP TABLE #dm_server_services
    CREATE TABLE #dm_server_services (
        _id                 tinyint IDENTITY(1, 1) NOT NULL,
        servicename         nvarchar(512) NOT NULL,
        startup_type_desc   nvarchar(512) NOT NULL,
        status_desc         nvarchar(512) NOT NULL,
        service_account     nvarchar(512) NOT NULL,
        cluster_nodename    nvarchar(512) NULL,
        PRIMARY KEY CLUSTERED (_id)
    );
    IF (OBJECT_ID('tempdb..#dm_server_services') IS NOT NULL) BEGIN;
        BEGIN TRY;
            INSERT INTO #dm_server_services
            SELECT servicename, startup_type_desc, status_desc, service_account, cluster_nodename
            FROM sys.dm_server_services;
        END TRY
        BEGIN CATCH;
            PRINT 'sys.dm_server_services is not supported on this version of SQL Server.';
        END CATCH;
    END;

    -- mask service accounts and cluster node name when requested
    IF (@MaskSensitive=1)
        UPDATE #dm_server_services
        SET service_account=dbo.fn_mask_value(service_account, 'account'),
            cluster_nodename=dbo.fn_mask_value(cluster_nodename, 'host');

    -- virtual machine type (0 none, 1 hypervisor, 2 other)
    IF (@version>='11.0')
        BEGIN TRY
            EXECUTE sp_executesql N'SELECT @vm=virtual_machine_type FROM sys.dm_os_sys_info',
                N'@vm int OUTPUT', @vm=@virtual_machine_type OUTPUT;
        END TRY
        BEGIN CATCH
        END CATCH;

    -- instant file initialization (SQL Server 2016 SP1 and later; stays n/a on older builds)
    BEGIN TRY
        EXECUTE sp_executesql N'SELECT @ifi=(CASE instant_file_initialization_enabled WHEN ''Y'' THEN ''Yes'' ELSE ''No'' END)
            FROM sys.dm_server_services WHERE servicename LIKE ''SQL Server (%''',
            N'@ifi nvarchar(3) OUTPUT', @ifi=@ifi OUTPUT;
    END TRY
    BEGIN CATCH
    END CATCH;

    -- IPv4 addresses that current TCP connections use to reach the instance
    -- (masked to the first two octets when requested)
    BEGIN TRY
        EXECUTE sp_executesql N'SELECT @ips=STUFF((SELECT DISTINCT '', ''+(CASE WHEN @mask=1 THEN dbo.fn_mask_value(local_net_address, ''ip'') ELSE local_net_address END)
            FROM sys.dm_exec_connections
            WHERE net_transport=''TCP'' AND local_net_address LIKE ''%.%.%.%'' AND local_net_address<>''127.0.0.1''
            FOR XML PATH('''')), 1, 2, '''')',
            N'@ips nvarchar(4000) OUTPUT, @mask bit', @ips=@ips OUTPUT, @mask=@MaskSensitive;
    END TRY
    BEGIN CATCH
    END CATCH;
    IF (@version<'11.0')
        EXECUTE sp_executesql N'
            SELECT @physical_memory=physical_memory_in_bytes,
                @virtual_memory=virtual_memory_in_bytes
            FROM sys.dm_os_sys_info',
            N'@physical_memory bigint OUTPUT, @virtual_memory bigint OUTPUT',
            @physical_memory=@physical_memory OUTPUT,
            @virtual_memory=@virtual_memory OUTPUT;
    IF (@version>='11.0')
        EXECUTE sp_executesql N'
            SELECT @physical_memory=physical_memory_kb*1024,
                @virtual_memory=virtual_memory_kb*1024
            FROM sys.dm_os_sys_info',
            N'@physical_memory bigint OUTPUT, @virtual_memory bigint OUTPUT',
            @physical_memory=@physical_memory OUTPUT,
            @virtual_memory=@virtual_memory OUTPUT;
 
    IF OBJECT_ID('tempdb..##TMP') IS NOT NULL BEGIN      DROP TABLE ##TMP    END
 
    DECLARE @ServiceUptime NVARCHAR(20);
    SELECT @ServiceUptime = CAST(DATEDIFF(HOUR,create_date,GETDATE()) AS nvarchar(16)) + ' Hours' FROM sys.databases WHERE database_id = 2
 
 
/**/
   declare @query1 nvarchar(max) ='SELECT
        (CASE WHEN @mask=1 THEN dbo.fn_mask_value(CAST(SERVERPROPERTY(''ComputerNamePhysicalNetBIOS'') AS nvarchar(128)), ''host'')
              ELSE CAST(SERVERPROPERTY(''ComputerNamePhysicalNetBIOS'') AS nvarchar(128)) END) AS [Physical_name],
        ISNULL(CAST(SERVERPROPERTY(''InstanceName'') AS nvarchar(128)), ''MSSQLSERVER'') AS [Instance_name],
        (CASE CAST(SERVERPROPERTY(''IsClustered'') AS bit) WHEN 1 THEN ISNULL(''Cluster node ''+sqlsrv.cluster_nodename, ''Clustered'') ELSE ''Stand-alone'' END)+
        (CASE WHEN SERVERPROPERTY(''IsHadrEnabled'')=1 THEN '' with Availability Groups'' ELSE '''' END)+
        (CASE cast(@virtual_machine_type as varchar(5))
            WHEN 1 THEN '' on Hypervisor''
            WHEN 2 THEN '' on virtual machine''
            ELSE '''' END) AS [Configuration],
        ''SQL Server ''+(CASE @version
            WHEN ''09.0'' THEN ''2005''
            WHEN ''10.0'' THEN ''2008''
            WHEN ''10.5'' THEN ''2008 R2''
            WHEN ''11.0'' THEN ''2012''
            WHEN ''12.0'' THEN ''2014''
            WHEN ''13.0'' THEN ''2016''
            WHEN ''14.0'' THEN ''2017''
            WHEN ''15.0'' THEN ''2019''
            WHEN ''16.0'' THEN ''2022''
            WHEN ''17.0'' THEN ''2025'' ELSE @version END)+'' ''+
            REPLACE(REPLACE(REPLACE(
                REPLACE(CAST(SERVERPROPERTY(''Edition'') AS nvarchar(128)), (CASE WHEN @version>=''13.0'' THEN '' (64-bit)'' ELSE '''' END), ''''), '' Edition'', ''''),
                ''Standard'', ''Std''), ''Enterprise'', ''Ent'') AS [Product_edition],
        CAST(SERVERPROPERTY(''ProductLevel'') AS nvarchar(128))+ISNULL('', ''+
            CAST(SERVERPROPERTY(''ProductUpdateLevel'') AS nvarchar(128)), '''')+'' (''+
            CAST(SERVERPROPERTY(''ProductVersion'') AS nvarchar(128))+'')'' AS [Level_CU],
 
        (CASE WHEN @max_server_memory/@mb> 2000000 THEN ''''
              ELSE
                (CASE WHEN @min_server_memory <@max_server_memory AND @min_server_memory >0
                    THEN LTRIM(dbo.fn_friendly_size(@min_server_memory))+'' - ''
                    ELSE '''' END)+
                LTRIM(dbo.fn_friendly_size(@max_server_memory))+
 
                (CASE WHEN @max_server_memory!=@physical_memory THEN '' / '' ELSE '''' END) END
		 )+
            LTRIM(dbo.fn_friendly_size(@physical_memory)) AS [Min_max_and_Physical mem],
      dbo.fn_friendly_size(@virtual_memory) AS [Virtual mem],
        CAST(sysinfo.cpu_count/sysinfo.hyperthread_ratio AS nvarchar(10))+
            ISNULL(''x''+CAST(NULLIF(sysinfo.hyperthread_ratio, 1) AS nvarchar(10)), '''')+
            ISNULL('' (''+CAST((SELECT NULLIF(MAX(memory_node_id), 0)+1
                              FROM sys.dm_os_memory_clerks
                              WHERE memory_node_id<64) AS nvarchar(10))+'' NUMA)'', '''') AS [Core_count],
        @LogicalCpuCount AS ''ASSIGNED ONLINE CPU #'',
        @OnlineCpuCount AS ''VISIBLE ONLINE CPU #'',
        @AssignedCPUsInfo AS AssignedCPUsInfo,
        ISNULL(CAST(NULLIF(cast(@max_degree_of_parallelism as nvarchar(max)), 0) AS nvarchar(10)), ''-'') AS [MaxDOP],
        dbo.fn_friendly_age(sysinfo.sqlserver_start_time, GETDATE()) AS ServerUptime,
        cast(@ServiceUptime as nvarchar(max)) AS ServiceUptime,
        CAST(SERVERPROPERTY(''Collation'') AS nvarchar(128)) AS [Server_Collation],
        sqlsrv.service_account AS [Service_acct],
      sqlagt.service_account AS [Agent svc acct],
        sqlagt.status_desc+'' (''+sqlagt.startup_type_desc+'')'' AS [SQL_Server_Agent]
        
              ,ISNULL(@ifi, ''n/a'') AS Is_IFI_Enabled
		  ,(select COUNT(database_id) from sys.databases where database_id >4 ) as [User_DB_Count]
			  ,(select SUM(size)/128 from sys.master_files where type <> 1 ) as [Total_DB_Size (MB)]
        ,ISNULL(@ips, '''') AS IP_Addresses
        INTO ##TMP
    FROM sys.dm_os_sys_info AS sysinfo WITH (NOLOCK)
    LEFT JOIN #dm_server_services AS sqlsrv ON sqlsrv.servicename LIKE ''SQL Server (%''
    LEFT JOIN #dm_server_services AS sqlagt ON sqlagt.servicename LIKE ''SQL Server Agent (%''
    JOIN sys.dm_server_services AS ss ON 1=1
    
    WHERE  
     LEFT(ss.servicename, 12) = ''SQL Server ('''
 
    DECLARE @ParmDefinition nvarchar(1000);
    SET @ParmDefinition = N'@virtual_machine_type int,  @version nvarchar(4),@max_server_memory bigint, @min_server_memory bigint, @max_degree_of_parallelism tinyint,  @mb bigint, @physical_memory bigint,@OnlineCpuCount int,@LogicalCpuCount int, @AssignedCPUsInfo NVARCHAR(128),@ServiceUptime NVARCHAR(8), @virtual_memory bigint, @ifi nvarchar(3), @ips nvarchar(4000), @mask bit ';
    EXECUTE sp_executesql @query1,@ParmDefinition, @virtual_machine_type=@virtual_machine_type, @version=@version, @max_server_memory=@max_server_memory,   @min_server_memory= @min_server_memory, @max_degree_of_parallelism=@max_degree_of_parallelism, @mb=@mb,@physical_memory=@physical_memory,@OnlineCpuCount =@OnlineCpuCount ,@LogicalCpuCount =@LogicalCpuCount ,@AssignedCPUsInfo=@AssignedCPUsInfo, @ServiceUptime=@ServiceUptime, @virtual_memory = @virtual_memory, @ifi=@ifi, @ips=@ips, @mask=@MaskSensitive
 

    ----------------------------------------------------------------------------------------------------------------
    -- INSTANCE DETAILS: more columns on the same row (OS, settings, jobs, HA, components, support end date)
    ----------------------------------------------------------------------------------------------------------------
    DECLARE @major int=CAST(PARSENAME(CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(20)), 4) AS int);
    DECLARE @os nvarchar(256), @mem_model nvarchar(60), @ctfp int, @tempdb_files int, @compress int,
            @jobs int, @failed int, @linked int, @repl int, @ls_p int, @ls_s int,
            @sysadmins int, @sessions int, @ags int, @nodes int, @eos char(7);

    -- operating system (SQL Server 2017 and later)
    BEGIN TRY
        EXECUTE sp_executesql N'SELECT @os=host_distribution+N'' ''+host_release FROM sys.dm_os_host_info', N'@os nvarchar(256) OUTPUT', @os=@os OUTPUT;
    END TRY BEGIN CATCH END CATCH;
    -- memory model: CONVENTIONAL / LOCK_PAGES / LARGE_PAGES (SQL Server 2016 SP1 and later)
    BEGIN TRY
        EXECUTE sp_executesql N'SELECT @m=sql_memory_model_desc FROM sys.dm_os_sys_info', N'@m nvarchar(60) OUTPUT', @m=@mem_model OUTPUT;
    END TRY BEGIN CATCH END CATCH;
    BEGIN TRY
        SELECT @ctfp=CAST(value_in_use AS int) FROM sys.configurations WHERE name=N'cost threshold for parallelism';
        SELECT @compress=CAST(value_in_use AS int) FROM sys.configurations WHERE name=N'backup compression default';
        SELECT @tempdb_files=COUNT(*) FROM tempdb.sys.database_files WHERE type=0;
        SELECT @sysadmins=COUNT(*) FROM sys.server_role_members AS m JOIN sys.server_principals AS r ON r.principal_id=m.role_principal_id WHERE r.name=N'sysadmin';
        SELECT @sessions=COUNT(*) FROM sys.dm_exec_sessions WHERE is_user_process=1;
        SELECT @linked=COUNT(*) FROM sys.servers WHERE is_linked=1;
        SELECT @repl=COUNT(*) FROM sys.databases WHERE is_published=1 OR is_merge_published=1 OR is_distributor=1;
    END TRY BEGIN CATCH END CATCH;
    BEGIN TRY
        SELECT @jobs=COUNT(*) FROM msdb.dbo.sysjobs WHERE enabled=1;
        SELECT @failed=COUNT(*) FROM msdb.dbo.sysjobhistory
        WHERE step_id=0 AND run_status=0 AND run_date>=CONVERT(int, CONVERT(char(8), DATEADD(DAY, -30, GETDATE()), 112));
        SELECT @ls_p=COUNT(*) FROM msdb.dbo.log_shipping_primary_databases;
        SELECT @ls_s=COUNT(*) FROM msdb.dbo.log_shipping_secondary_databases;
    END TRY BEGIN CATCH END CATCH;
    -- availability groups (2012+) and failover cluster nodes
    BEGIN TRY
        EXECUTE sp_executesql N'SELECT @n=COUNT(*) FROM sys.availability_groups', N'@n int OUTPUT', @n=@ags OUTPUT;
    END TRY BEGIN CATCH END CATCH;
    BEGIN TRY
        EXECUTE sp_executesql N'SELECT @n=COUNT(*) FROM sys.dm_os_cluster_nodes', N'@n int OUTPUT', @n=@nodes OUTPUT;
    END TRY BEGIN CATCH END CATCH;

    -- end of extended support by major version (year-month, Microsoft lifecycle policy, checked December 2026)
    SET @eos=(CASE @major WHEN 9 THEN '2016-04' WHEN 10 THEN '2019-07' WHEN 11 THEN '2022-07' WHEN 12 THEN '2024-07'
                          WHEN 13 THEN '2026-07' WHEN 14 THEN '2027-10' WHEN 15 THEN '2030-01' WHEN 16 THEN '2033-01'
                          WHEN 17 THEN '2036-01' END);

    ALTER TABLE ##TMP ADD [Operating_system] nvarchar(256), [Memory_model] nvarchar(60), [Auth_mode] varchar(10),
        [Sysadmin_members] int, [Cost_threshold_for_parallelism] int, [TempDB_data_files] int, [Backup_compression_default] int,
        [FCI_nodes] int, [Availability_groups] int, [Agent_jobs_enabled] int, [Failed_jobs_30d] int, [Linked_servers] int,
        [Replication_databases] int, [LogShipping_primary] int, [LogShipping_secondary] int, [SSISDB] varchar(3), [ReportServer] varchar(3),
        [User_sessions_now] int, [Extended_support_end] char(7), [Support_status] varchar(10), [Masked] varchar(3);
    UPDATE ##TMP SET
        [Operating_system]=ISNULL(@os, 'n/a'),
        [Memory_model]=ISNULL(@mem_model, 'n/a'),
        [Auth_mode]=(CASE SERVERPROPERTY('IsIntegratedSecurityOnly') WHEN 1 THEN 'Windows' ELSE 'Mixed' END),
        [Sysadmin_members]=@sysadmins,
        [Cost_threshold_for_parallelism]=@ctfp,
        [TempDB_data_files]=@tempdb_files,
        [Backup_compression_default]=@compress,
        [FCI_nodes]=@nodes,
        [Availability_groups]=@ags,
        [Agent_jobs_enabled]=@jobs,
        [Failed_jobs_30d]=@failed,
        [Linked_servers]=@linked,
        [Replication_databases]=@repl,
        [LogShipping_primary]=@ls_p,
        [LogShipping_secondary]=@ls_s,
        [SSISDB]=(CASE WHEN DB_ID(N'SSISDB') IS NULL THEN 'No' ELSE 'Yes' END),
        [ReportServer]=(CASE WHEN DB_ID(N'ReportServer') IS NULL THEN 'No' ELSE 'Yes' END),
        [User_sessions_now]=@sessions,
        [Extended_support_end]=@eos,
        [Support_status]=(CASE WHEN @eos IS NULL THEN 'n/a' WHEN CONVERT(char(7), GETDATE(), 120)>@eos THEN 'Ended' ELSE 'Supported' END),
        [Masked]=(CASE WHEN @MaskSensitive=1 THEN 'Yes' ELSE 'No' END);

    SET @TableQuery = 'SELECT
        --[Physical_name],
        --[Instance_name],
        --[Configuration],
        --[Product_edition],
        --[Level_CU],
        --[Min_max_and_Physical mem],
        --[Core_count],
        --[MaxDOP],
        --[Uptime],
        --[Server_Collation],
        --[Service_acct],
        --[SQL_Server_Agent],
        --[SQLAdminPremiumVersion],
        --[Is_IFI_Enabled],
        *
    FROM ##TMP'
 
    
        EXEC (@TableQuery)
   
 
    -- additional result: availability group replicas (only when the instance has availability groups)
    IF (ISNULL(@ags, 0)>0)
        EXECUTE sp_executesql N'SELECT
            (CASE WHEN @mask=1 THEN dbo.fn_mask_value(ag.name, ''host'') ELSE ag.name END) AS [Availability_group],
            (CASE WHEN @mask=1 THEN dbo.fn_mask_value(ar.replica_server_name, ''host'') ELSE ar.replica_server_name END) AS [Replica],
            ar.availability_mode_desc AS [Availability_mode],
            ar.failover_mode_desc AS [Failover_mode],
            ar.secondary_role_allow_connections_desc AS [Secondary_connections]
        FROM sys.availability_groups AS ag
        JOIN sys.availability_replicas AS ar ON ar.group_id=ag.group_id
        ORDER BY ag.name, ar.replica_server_name', N'@mask bit', @mask=@MaskSensitive;

    -- additional result: workload sample (only when @SampleSeconds > 0)
    IF (@SampleSeconds>0) BEGIN;
        DECLARE @b1 bigint, @t1 bigint, @b2 bigint, @t2 bigint, @delay char(8)=CONVERT(char(8), DATEADD(SECOND, @SampleSeconds, 0), 108);
        SELECT @b1=MAX(CASE WHEN counter_name LIKE N'Batch Requests/sec%' AND object_name LIKE N'%SQL Statistics%' THEN cntr_value END),
               @t1=MAX(CASE WHEN counter_name LIKE N'Transactions/sec%' AND object_name LIKE N'%:Databases%' AND instance_name=N'_Total' THEN cntr_value END)
        FROM sys.dm_os_performance_counters;
        WAITFOR DELAY @delay;
        SELECT @b2=MAX(CASE WHEN counter_name LIKE N'Batch Requests/sec%' AND object_name LIKE N'%SQL Statistics%' THEN cntr_value END),
               @t2=MAX(CASE WHEN counter_name LIKE N'Transactions/sec%' AND object_name LIKE N'%:Databases%' AND instance_name=N'_Total' THEN cntr_value END)
        FROM sys.dm_os_performance_counters;
        SELECT @SampleSeconds AS [Sample_seconds],
               CAST((@b2-@b1)*1.0/@SampleSeconds AS decimal(18, 1)) AS [Batch_requests_per_sec],
               CAST((@t2-@t1)*1.0/@SampleSeconds AS decimal(18, 1)) AS [Transactions_per_sec];
    END;

    DROP TABLE ##TMP

    -- remove every object this script created (including this procedure)
    IF (@CleanupObjects=1) BEGIN;
        IF OBJECT_ID('dbo.fn_format_number', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_format_number];
        IF OBJECT_ID('dbo.fn_friendly_age', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_friendly_age];
        IF OBJECT_ID('dbo.fn_friendly_size', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_friendly_size];
        IF OBJECT_ID('dbo.fn_friendly_time', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_friendly_time];
        IF OBJECT_ID('dbo.fn_mask_value', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_mask_value];
        IF OBJECT_ID('dbo.sp_ServerInfo', 'P') IS NOT NULL DROP PROCEDURE [dbo].[sp_ServerInfo];
        IF OBJECT_ID('dbo.sp_DatabaseInfo', 'P') IS NOT NULL DROP PROCEDURE [dbo].[sp_DatabaseInfo];
    END;
GO
CREATE PROCEDURE sp_DatabaseInfo
	@MaskSensitive bit = 0,		-- 1: mask database names
	@CleanupObjects bit = 0		-- 1: drop all objects created by this script after the result is returned
AS
SET NOCOUNT ON;
DECLARE @version nvarchar(4)=LEFT(CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(10)), 4), @sql nvarchar(max);
DECLARE @phys nvarchar(128)=CAST(SERVERPROPERTY('ComputerNamePhysicalNetBIOS') AS nvarchar(128)),
        @inst nvarchar(128)=ISNULL(CAST(SERVERPROPERTY('InstanceName') AS nvarchar(128)), 'MSSQLSERVER');
IF (@MaskSensitive=1) SET @phys=dbo.fn_mask_value(@phys, 'host');
IF (@version LIKE '9%') SET @version=LEFT('0'+@version, 4);

-- one row per database: size, recovery model, risk flags, last backups and last good CHECKDB
SET @sql=N'SELECT
    @phys AS [Physical_name],
    @inst AS [Instance_name],
    (CASE WHEN @mask=1 THEN dbo.fn_mask_value(d.name, ''host'') ELSE d.name END) AS [Database_name],
    d.state_desc AS [State],
    d.recovery_model_desc AS [Recovery_model],
    d.compatibility_level AS [Compat_level],
    d.collation_name AS [Collation],
    CAST(sz.data_mb/1024.0 AS decimal(18, 2)) AS [Data_GB],
    CAST(sz.log_mb/1024.0 AS decimal(18, 2)) AS [Log_GB],
    d.is_encrypted AS [TDE],
    '+(CASE WHEN @version>='11.0' THEN N'(CASE WHEN d.replica_id IS NULL THEN ''No'' ELSE ''Yes'' END)' ELSE N'''n/a''' END)+N' AS [In_AG],
    d.is_read_only AS [Read_only],
    d.is_auto_close_on AS [Auto_close],
    d.is_auto_shrink_on AS [Auto_shrink],
    d.page_verify_option_desc AS [Page_verify],
    bk.last_full AS [Last_full_backup],
    bk.last_log AS [Last_log_backup],
    NULLIF(CAST(DATABASEPROPERTYEX(d.name, ''LastGoodCheckDbTime'') AS datetime), ''19000101'') AS [Last_good_CHECKDB]
FROM sys.databases AS d
CROSS APPLY (SELECT SUM(CASE WHEN type=1 THEN size ELSE 0 END)/128.0 AS log_mb,
                    SUM(CASE WHEN type<>1 THEN size ELSE 0 END)/128.0 AS data_mb
             FROM sys.master_files WHERE database_id=d.database_id) AS sz
OUTER APPLY (SELECT MAX(CASE WHEN type=''D'' THEN backup_finish_date END) AS last_full,
                    MAX(CASE WHEN type=''L'' THEN backup_finish_date END) AS last_log
             FROM msdb.dbo.backupset WHERE database_name=d.name) AS bk
ORDER BY d.database_id';
EXECUTE sp_executesql @sql, N'@mask bit, @phys nvarchar(128), @inst nvarchar(128)', @mask=@MaskSensitive, @phys=@phys, @inst=@inst;

-- remove every object this script created (including this procedure)
IF (@CleanupObjects=1) BEGIN;
    IF OBJECT_ID('dbo.fn_format_number', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_format_number];
    IF OBJECT_ID('dbo.fn_friendly_age', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_friendly_age];
    IF OBJECT_ID('dbo.fn_friendly_size', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_friendly_size];
    IF OBJECT_ID('dbo.fn_friendly_time', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_friendly_time];
    IF OBJECT_ID('dbo.fn_mask_value', 'FN') IS NOT NULL DROP FUNCTION [dbo].[fn_mask_value];
    IF OBJECT_ID('dbo.sp_ServerInfo', 'P') IS NOT NULL DROP PROCEDURE [dbo].[sp_ServerInfo];
    IF OBJECT_ID('dbo.sp_DatabaseInfo', 'P') IS NOT NULL DROP PROCEDURE [dbo].[sp_DatabaseInfo];
END;
GO
 /*run below query after created objects*/
-- Single edit point. Run the whole block; it returns the instance summary (one row) and the database list.
-- @MaskSensitive = 1 masks host names (SQ****01), IP addresses (xxx.xxx.10.25), service accounts, database and replica names
-- @SampleSeconds > 0 also samples batch requests/sec and transactions/sec (use at peak hours, e.g. 60)
-- @CleanupObjects = 1 drops all objects created by this script after the last result is returned

DECLARE @MaskSensitive bit = 0, @SampleSeconds smallint = 0, @CleanupObjects bit = 0;
exec master.dbo.sp_ServerInfo @MaskSensitive = @MaskSensitive, @SampleSeconds = @SampleSeconds;
exec master.dbo.sp_DatabaseInfo @MaskSensitive = @MaskSensitive, @CleanupObjects = @CleanupObjects;


GO
