/*
  Aryasoft - SQL Server Upgrade Questionnaire: data collection script
  Aryasoft - SQL Server Upgrade Soru Seti: veri toplama script'i

  READ-ONLY. Creates no objects, changes no settings, reads no user data. It only reads
  server/system views and msdb history. Temp tables are dropped when the session ends.
  YALNIZCA OKUR. Nesne oluşturmaz, ayar değiştirmez, kullanıcı verisini okumaz.

  Permissions / Yetki : sysadmin (recommended / önerilir). Without it some answers are blank.
  Versions / Sürüm    : written for SQL Server 2012 and later; some columns need a newer version.
  Run / Çalıştırma    : run once per instance; for best connection samples run it at a busy hour.
                        Her instance'ta bir kez çalıştırın; en iyi bağlantı örneği için yoğun saatte.

  Set the two variables below, then run the whole file.
  Aşağıdaki iki değişkeni ayarlayın, sonra dosyanın tamamını çalıştırın.

  Output / Çıktı: ONE result set with 53 rows (No, Answer, Status) / TEK sonuç kümesi, 53 satır
    Paste the last TWO columns (Answer, Status) into cell G2 of the sheet "Sorular" / "Questions".
    Use "Copy" (not "Copy with headers") in SSMS. Do not paste the "No" column.
    Son İKİ sütunu (Cevap, Durum) "Sorular" / "Questions" sayfasında G2 hücresine yapıştırın.

  Instance and database inventory is NOT collected here. Use Aryasoft's inventory script
  (sp_ServerInfo / sp_DatabaseInfo) in ../Inventory and paste its results into the sheets
  "Instance Information" and "Database Information".
  Instance ve veritabanı envanteri burada toplanmaz; ../Inventory klasöründeki envanter
  script'ini (sp_ServerInfo / sp_DatabaseInfo) kullanın.
*/
USE master;
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;   -- required for the XML string aggregation (sqlcmd defaults to OFF)

DECLARE @Lang          char(2) = 'TR';   -- 'TR' or 'EN'
DECLARE @MaskSensitive bit     = 0;      -- 1 = mask server name and service accounts / sunucu adı ve servis hesaplarını maskeler

------------------------------------------------------------------------------------------
DECLARE @t bit = CASE WHEN UPPER(@Lang) = 'EN' THEN 0 ELSE 1 END;   -- 1 = Turkish
DECLARE @m bit = @MaskSensitive;
DECLARE @nl nvarchar(10) = N'';
DECLARE @X nvarchar(max);
DECLARE @i int;

IF OBJECT_ID('tempdb..#A')   IS NOT NULL DROP TABLE #A;
IF OBJECT_ID('tempdb..#Per') IS NOT NULL DROP TABLE #Per;
IF OBJECT_ID('tempdb..#Bk')  IS NOT NULL DROP TABLE #Bk;
IF OBJECT_ID('tempdb..#Vol') IS NOT NULL DROP TABLE #Vol;
IF OBJECT_ID('tempdb..#TF')  IS NOT NULL DROP TABLE #TF;

CREATE TABLE #A(no int PRIMARY KEY, ans nvarchar(max) NULL, partial bit NOT NULL DEFAULT 0);
SET @i = 1; WHILE @i <= 53 BEGIN INSERT #A(no) VALUES(@i); SET @i += 1; END;

------------------------------------------------------------------------------------------
-- Basic facts
------------------------------------------------------------------------------------------
DECLARE @srvRaw nvarchar(256) = CAST(SERVERPROPERTY('ServerName') AS nvarchar(256));
DECLARE @srv nvarchar(256) = CASE WHEN @m = 1 THEN LEFT(@srvRaw, 2) + N'****' + RIGHT(@srvRaw, 2) ELSE @srvRaw END;
DECLARE @ver nvarchar(50) = CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(50));
DECLARE @major int = CAST(LEFT(@ver, CHARINDEX('.', @ver) - 1) AS int);
DECLARE @verName nvarchar(30) = CASE @major WHEN 10 THEN N'2008/2008 R2' WHEN 11 THEN N'2012' WHEN 12 THEN N'2014' WHEN 13 THEN N'2016'
                                            WHEN 14 THEN N'2017' WHEN 15 THEN N'2019' WHEN 16 THEN N'2022' WHEN 17 THEN N'2025' ELSE N'?' END;
DECLARE @edition nvarchar(128) = CAST(SERVERPROPERTY('Edition') AS nvarchar(128));
DECLARE @level nvarchar(50) = ISNULL(CAST(SERVERPROPERTY('ProductLevel') AS nvarchar(50)), N'');
DECLARE @upd nvarchar(50) = ISNULL(CAST(SERVERPROPERTY('ProductUpdateLevel') AS nvarchar(50)), N'');
DECLARE @os nvarchar(200) = REPLACE(REPLACE(REPLACE(LTRIM(SUBSTRING(@@VERSION, CHARINDEX(N' on ', @@VERSION) + 4, 200)), CHAR(13), N''), CHAR(10), N''), CHAR(9), N'');
DECLARE @cpu int, @ramGB decimal(18,1), @ratio int, @vm nvarchar(60), @startTime datetime;
SELECT @cpu = cpu_count, @ramGB = physical_memory_kb / 1048576.0, @ratio = hyperthread_ratio,
       @vm = virtual_machine_type_desc, @startTime = sqlserver_start_time
FROM sys.dm_os_sys_info;
DECLARE @vmTxt nvarchar(40) = CASE WHEN @vm = 'NONE' THEN IIF(@t = 1, N'Fiziksel', N'Physical') ELSE IIF(@t = 1, N'Sanal (', N'Virtual (') + @vm + N')' END;
DECLARE @dataGB decimal(18,1) = (SELECT SUM(CAST(size AS bigint)) * 8 / 1048576.0 FROM sys.master_files WHERE type = 0 AND database_id > 4);
DECLARE @logGB  decimal(18,1) = (SELECT SUM(CAST(size AS bigint)) * 8 / 1048576.0 FROM sys.master_files WHERE type = 1 AND database_id > 4);
DECLARE @nDb int = (SELECT COUNT(*) FROM sys.databases WHERE database_id > 4);

-- Per-database facts (online databases only)
CREATE TABLE #Per(db sysname, uobj int NULL, asm int NULL, ftc int NULL);
DECLARE @db sysname, @sql nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.databases WHERE state_desc = 'ONLINE' AND HAS_DBACCESS(name) = 1;
OPEN c; FETCH NEXT FROM c INTO @db;
WHILE @@FETCH_STATUS = 0 BEGIN
    SET @sql = N'USE ' + QUOTENAME(@db) + N'; INSERT #Per SELECT DB_NAME(), '
             + N'(SELECT COUNT(*) FROM sys.objects WHERE is_ms_shipped = 0 AND type IN (''U'',''P'',''V'',''FN'',''IF'',''TF'',''TR'')), '
             + N'(SELECT COUNT(*) FROM sys.assemblies WHERE is_user_defined = 1), '
             + N'(SELECT COUNT(*) FROM sys.fulltext_catalogs);';
    BEGIN TRY EXEC (@sql); END TRY BEGIN CATCH END CATCH;
    FETCH NEXT FROM c INTO @db;
END;
CLOSE c; DEALLOCATE c;

-- Backup facts
CREATE TABLE #Bk(db sysname, lastFull datetime NULL, lastLog datetime NULL);
INSERT #Bk
SELECT d.name,
       MAX(CASE WHEN b.type = 'D' THEN b.backup_finish_date END),
       MAX(CASE WHEN b.type = 'L' THEN b.backup_finish_date END)
FROM sys.databases d LEFT JOIN msdb.dbo.backupset b ON b.database_name = d.name
WHERE d.name <> 'tempdb'
GROUP BY d.name;

-- Volumes
CREATE TABLE #Vol(mount nvarchar(512), totalGB decimal(18,0), freeGB decimal(18,0));
INSERT #Vol
SELECT DISTINCT vs.volume_mount_point, vs.total_bytes / 1073741824.0, vs.available_bytes / 1073741824.0
FROM sys.master_files f CROSS APPLY sys.dm_os_volume_stats(f.database_id, f.file_id) vs;

-- Trace flags
CREATE TABLE #TF(TraceFlag int, Status int, Global int, Session int);
BEGIN TRY INSERT #TF EXEC ('DBCC TRACESTATUS(-1) WITH NO_INFOMSGS'); END TRY BEGIN CATCH END CATCH;

-- HADR
DECLARE @ag int = 0, @agr int = 0;
IF CAST(ISNULL(SERVERPROPERTY('IsHadrEnabled'), 0) AS int) = 1
    EXEC sp_executesql N'SELECT @a = COUNT(*) FROM sys.availability_groups; SELECT @b = COUNT(*) FROM sys.availability_replicas;',
                       N'@a int OUT, @b int OUT', @a = @ag OUT, @b = @agr OUT;

------------------------------------------------------------------------------------------
-- A. Project goals (manual) : 1-7 are left blank on purpose
------------------------------------------------------------------------------------------

-- 8  Instances
UPDATE #A SET partial = 1, ans = IIF(@t = 1,
    N'Bu instance: ' + @srv + N'; çalışma süresi: ' + CAST(DATEDIFF(DAY, @startTime, GETDATE()) AS nvarchar(10)) + N' gün. [Elle ekleyin: ortam (production/test/dev) ve diğer instance''lar. Script''i her instance''ta çalıştırın.]',
    N'This instance: ' + @srv + N'; uptime: ' + CAST(DATEDIFF(DAY, @startTime, GETDATE()) AS nvarchar(10)) + N' days. [Add manually: environment (production/test/dev) and the other instances. Run the script on every instance.]')
WHERE no = 8;

-- 9  Version / edition / CU
UPDATE #A SET ans = IIF(@t = 1, N'SQL Server ', N'SQL Server ') + @verName + N' (' + @ver + N'), ' + @edition + N', '
    + IIF(@t = 1, N'servis paketi/seviye: ', N'service pack/level: ') + @level + IIF(@upd = N'', N'', IIF(@t = 1, N', güncelleme: ', N', update: ') + @upd)
WHERE no = 9;

-- 10 OS / virtual or physical
UPDATE #A SET ans = @os + N'; ' + @vmTxt WHERE no = 10;

-- 11 CPU / RAM / disk
SET @X = STUFF((SELECT N'; ' + mount + N' ' + CAST(freeGB AS nvarchar(20)) + N'/' + CAST(totalGB AS nvarchar(20)) + N' GB' FROM #Vol ORDER BY mount FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET ans = IIF(@t = 1, N'CPU (mantıksal): ', N'CPU (logical): ') + CAST(@cpu AS nvarchar(10)) + IIF(@t = 1, N'; yaklaşık soket: ', N'; approx. sockets: ') + CAST(@cpu / NULLIF(@ratio, 0) AS nvarchar(10))
    + N'; RAM: ' + CAST(@ramGB AS nvarchar(20)) + N' GB; max server memory: ' + CAST((SELECT value_in_use FROM sys.configurations WHERE name = 'max server memory (MB)') AS nvarchar(20)) + N' MB; '
    + IIF(@t = 1, N'disk (boş/toplam): ', N'disk (free/total): ') + ISNULL(@X, N'?')
WHERE no = 11;

-- 12 Databases / size
UPDATE #A SET partial = 1, ans = CAST(@nDb AS nvarchar(10)) + IIF(@t = 1, N' kullanıcı veritabanı; veri: ', N' user databases; data: ') + CAST(@dataGB AS nvarchar(20)) + IIF(@t = 1, N' GB, log: ', N' GB, log: ') + CAST(@logGB AS nvarchar(20))
    + IIF(@t = 1, N' GB; en büyük: ', N' GB; largest: ')
    + ISNULL((SELECT TOP 1 DB_NAME(database_id) + N' (' + CAST(CAST(SUM(CAST(size AS bigint)) * 8 / 1048576.0 AS decimal(18,1)) AS nvarchar(20)) + N' GB)' FROM sys.master_files WHERE database_id > 4 GROUP BY database_id ORDER BY SUM(CAST(size AS bigint)) DESC), N'-')
    + IIF(@t = 1, N'. [Elle ekleyin: büyüme hızı]', N'. [Add manually: growth rate]')
WHERE no = 12;

-- 13 Compatibility levels
SET @X = STUFF((SELECT N'; ' + CAST(compatibility_level AS nvarchar(5)) + N': ' + CAST(COUNT(*) AS nvarchar(10)) + IIF(@t = 1, N' veritabanı', N' DB')
                FROM sys.databases WHERE database_id > 4 GROUP BY compatibility_level ORDER BY compatibility_level FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET ans = ISNULL(@X, N'-') + IIF(@t = 1, N'. Instance varsayılanı: ', N'. Instance default: ') + CAST(@major * 10 AS nvarchar(5)) WHERE no = 13;

-- 14 Collation
SET @X = STUFF((SELECT N', ' + name + N' (' + collation_name + N')' FROM sys.databases WHERE database_id > 4 AND collation_name <> CAST(SERVERPROPERTY('Collation') AS nvarchar(128)) FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET ans = IIF(@t = 1, N'Sunucu: ', N'Server: ') + CAST(SERVERPROPERTY('Collation') AS nvarchar(128)) + IIF(@t = 1, N'. Farklı collation''lı veritabanları: ', N'. Databases with a different collation: ') + ISNULL(LEFT(@X, 600), IIF(@t = 1, N'yok', N'none')) WHERE no = 14;

-- 15 Unused / removable candidates
DECLARE @off nvarchar(max) = STUFF((SELECT N', ' + name + N' (' + state_desc + N')' FROM sys.databases WHERE state_desc <> 'ONLINE' FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
DECLARE @old nvarchar(max) = STUFF((SELECT N', ' + db FROM #Bk WHERE db NOT IN ('master', 'model', 'msdb') AND (lastFull IS NULL OR lastFull < DATEADD(DAY, -90, GETDATE())) FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET partial = 1, ans = IIF(@t = 1, N'Çevrimdışı/sorunlu: ', N'Offline/problem: ') + ISNULL(LEFT(@off, 400), IIF(@t = 1, N'yok', N'none'))
    + IIF(@t = 1, N'; son 90 günde full yedeği olmayan: ', N'; no full backup in the last 90 days: ') + ISNULL(LEFT(@old, 400), IIF(@t = 1, N'yok', N'none'))
    + IIF(@t = 1, N'. [Elle ekleyin: silinebilecek veritabanları]', N'. [Add manually: databases that can be removed]')
WHERE no = 15;

-- 16 Custom objects in system databases
SET @X = STUFF((SELECT N', ' + db + N': ' + CAST(uobj AS nvarchar(10)) FROM #Per WHERE db IN ('master', 'msdb', 'model') AND uobj > 0 FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET ans = IIF(@t = 1, N'Sistem veritabanlarındaki kullanıcı nesneleri: ', N'User objects in system databases: ') + ISNULL(@X, IIF(@t = 1, N'yok', N'none')) WHERE no = 16;

-- 17 Performance: manual

-- 18 HA
DECLARE @mir int = (SELECT COUNT(*) FROM sys.database_mirroring WHERE mirroring_guid IS NOT NULL);
DECLARE @lsP int = (SELECT COUNT(*) FROM msdb.dbo.log_shipping_primary_databases);
DECLARE @lsS int = (SELECT COUNT(*) FROM msdb.dbo.log_shipping_secondary_databases);
DECLARE @haTxt nvarchar(400) = IIF(@t = 1, N'Always On: ', N'Always On: ') + IIF(CAST(ISNULL(SERVERPROPERTY('IsHadrEnabled'), 0) AS int) = 1, CAST(@ag AS nvarchar(10)) + IIF(@t = 1, N' AG, ', N' AG, ') + CAST(@agr AS nvarchar(10)) + IIF(@t = 1, N' replika', N' replicas'), IIF(@t = 1, N'yok', N'none'))
    + N'; FCI: ' + IIF(CAST(ISNULL(SERVERPROPERTY('IsClustered'), 0) AS int) = 1, IIF(@t = 1, N'var', N'yes'), IIF(@t = 1, N'yok', N'none'))
    + N'; Mirroring: ' + CAST(@mir AS nvarchar(10)) + N' DB; Log shipping: ' + CAST(@lsP AS nvarchar(10)) + IIF(@t = 1, N' birincil, ', N' primary, ') + CAST(@lsS AS nvarchar(10)) + IIF(@t = 1, N' ikincil', N' secondary');
UPDATE #A SET partial = 1, ans = @haTxt + IIF(@t = 1, N'. [Elle ekleyin: düğüm sayısı ve rolleri]', N'. [Add manually: node count and roles]') WHERE no = 18;

-- 19 Replication
DECLARE @pub int = (SELECT COUNT(*) FROM sys.databases WHERE is_published = 1), @sub int = (SELECT COUNT(*) FROM sys.databases WHERE is_subscribed = 1),
        @mrg int = (SELECT COUNT(*) FROM sys.databases WHERE is_merge_published = 1), @dist int = (SELECT COUNT(*) FROM sys.databases WHERE is_distributor = 1);
UPDATE #A SET ans = IIF(@pub + @sub + @mrg + @dist = 0, IIF(@t = 1, N'Replikasyon yok (bu instance''ta).', N'No replication (on this instance).'),
    IIF(@t = 1, N'Publisher: ', N'Publisher: ') + CAST(@pub AS nvarchar(10)) + N'; subscriber: ' + CAST(@sub AS nvarchar(10)) + N'; merge: ' + CAST(@mrg AS nvarchar(10)) + N'; distributor: ' + CAST(@dist AS nvarchar(10)) + IIF(@t = 1, N' veritabanı.', N' databases.'))
WHERE no = 19;

-- 20 DR: manual

-- 21 / 22 Other consumers: current sessions
SET @X = STUFF((SELECT DISTINCT TOP 15 N', ' + program_name FROM sys.dm_exec_sessions
                WHERE is_user_process = 1 AND ISNULL(program_name, N'') <> N'' AND program_name NOT LIKE N'Microsoft SQL Server Management Studio%' AND program_name NOT LIKE N'SQLAgent%' AND program_name NOT LIKE N'azdata%'
                FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
DECLARE @hosts int = (SELECT COUNT(DISTINCT host_name) FROM sys.dm_exec_sessions WHERE is_user_process = 1 AND host_name IS NOT NULL);
UPDATE #A SET partial = 1, ans = IIF(@t = 1, N'Anlık oturumlarda ', N'Current sessions come from ') + CAST(@hosts AS nvarchar(10)) + IIF(@t = 1, N' farklı istemci makine var. Programlar: ', N' different client machines. Programs: ') + ISNULL(LEFT(@X, 500), N'-')
    + IIF(@t = 1, N'. [Elle ekleyin: raporlama/ikincil kullanan sistemler]', N'. [Add manually: systems using reporting/secondary replicas]')
WHERE no = 21;
UPDATE #A SET partial = 1, ans = IIF(@t = 1, N'Anlık oturumlardaki programlar (yoğun saatte çalıştırın): ', N'Programs in current sessions (run at a busy hour): ') + ISNULL(LEFT(@X, 500), N'-')
    + IIF(@t = 1, N'. [Elle ekleyin: uygulama, üretici ve sahibi - "Uygulamalar" sayfası]', N'. [Add manually: application, vendor and owner - "Applications" sheet]')
WHERE no = 22;

-- 25 Drivers (client interface)
SET @X = STUFF((SELECT N'; ' + ISNULL(client_interface_name, N'?') + N': ' + CAST(COUNT(*) AS nvarchar(10)) FROM sys.dm_exec_sessions WHERE is_user_process = 1 GROUP BY client_interface_name FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET partial = 1, ans = IIF(@t = 1, N'Anlık oturumlarda istemci arayüzü: ', N'Client interface in current sessions: ') + ISNULL(@X, N'-')
    + IIF(@t = 1, N'. [Elle ekleyin: sürücü sürümü - uygulama sunucusunda ODBC/OLE DB sürümüne bakın]', N'. [Add manually: driver version - check the ODBC/OLE DB version on the application server]')
WHERE no = 25;

-- 26 Encryption / linked server providers
DECLARE @enc nvarchar(200) = STUFF((SELECT N', ' + CASE WHEN encrypt_option = 'TRUE' THEN IIF(@t = 1, N'şifreli', N'encrypted') ELSE IIF(@t = 1, N'şifresiz', N'unencrypted') END + N': ' + CAST(COUNT(*) AS nvarchar(10)) FROM sys.dm_exec_connections GROUP BY encrypt_option FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
DECLARE @force nvarchar(20) = (SELECT TOP 1 CAST(value_data AS nvarchar(20)) FROM sys.dm_server_registry WHERE value_name = 'ForceEncryption');
DECLARE @prov nvarchar(max) = STUFF((SELECT DISTINCT N', ' + provider FROM sys.servers WHERE is_linked = 1 AND provider IS NOT NULL FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET partial = 1, ans = IIF(@t = 1, N'Bağlantılar: ', N'Connections: ') + ISNULL(@enc, N'-') + N'; ForceEncryption: ' + ISNULL(@force, IIF(@t = 1, N'ayarlı değil (0)', N'not set (0)'))
    + IIF(@t = 1, N'; linked server sağlayıcıları: ', N'; linked server providers: ') + ISNULL(LEFT(@prov, 300), IIF(@t = 1, N'yok', N'none'))
    + IIF(@t = 1, N'. [Elle ekleyin: bağlantı dizelerindeki Encrypt/TrustServerCertificate ayarları]', N'. [Add manually: Encrypt/TrustServerCertificate settings in connection strings]')
WHERE no = 26;

-- 27 Deprecated features
SET @X = STUFF((SELECT TOP 15 N', ' + RTRIM(instance_name) + N' (' + CAST(cntr_value AS nvarchar(20)) + N')' FROM sys.dm_os_performance_counters
                WHERE object_name LIKE N'%Deprecated Features%' AND counter_name LIKE N'Usage%' AND cntr_value > 0 AND instance_name <> N'_Total' ORDER BY cntr_value DESC FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET ans = IIF(@t = 1, N'Başlangıçtan beri kullanılan kullanımdan kalkmış özellikler: ', N'Deprecated features used since startup: ') + ISNULL(LEFT(@X, 600), IIF(@t = 1, N'kayıt yok', N'none recorded'))
    + IIF(@t = 1, N' (sayaç, instance yeniden başladığında sıfırlanır)', N' (counters reset at instance restart)')
WHERE no = 27;

-- 29 Agent jobs
DECLARE @jobs int = (SELECT COUNT(*) FROM msdb.dbo.sysjobs), @jobsOn int = (SELECT COUNT(*) FROM msdb.dbo.sysjobs WHERE enabled = 1);
SET @X = STUFF((SELECT N', ' + subsystem + N': ' + CAST(COUNT(*) AS nvarchar(10)) FROM msdb.dbo.sysjobsteps WHERE subsystem <> 'TSQL' GROUP BY subsystem FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET ans = CAST(@jobs AS nvarchar(10)) + IIF(@t = 1, N' job (', N' jobs (') + CAST(@jobsOn AS nvarchar(10)) + IIF(@t = 1, N' etkin). T-SQL dışı adımlar: ', N' enabled). Non-T-SQL steps: ') + ISNULL(@X, IIF(@t = 1, N'yok', N'none')) WHERE no = 29;

-- 30 Linked servers
SET @X = STUFF((SELECT N'; ' + name + N' (' + ISNULL(provider, N'?') + N')' FROM sys.servers WHERE is_linked = 1 FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET partial = IIF(@X IS NULL, 0, 1), ans = ISNULL(LEFT(@X, 800), IIF(@t = 1, N'Linked server yok.', N'No linked servers.')) + IIF(@X IS NULL, N'', IIF(@t = 1, N' [Elle ekleyin: bağlandıkları sistemler ve kullanılan kimlik]', N' [Add manually: the systems they connect to and the identity used]')) WHERE no = 30;

-- 31 SSIS / SSRS / SSAS
DECLARE @ssis nvarchar(10) = IIF(EXISTS (SELECT 1 FROM sys.databases WHERE name = 'SSISDB'), IIF(@t = 1, N'var', N'yes'), IIF(@t = 1, N'yok', N'no'));
DECLARE @rs   nvarchar(10) = IIF(EXISTS (SELECT 1 FROM sys.databases WHERE name LIKE 'ReportServer%'), IIF(@t = 1, N'var', N'yes'), IIF(@t = 1, N'yok', N'no'));
UPDATE #A SET partial = 1, ans = N'SSISDB: ' + @ssis + N'; ReportServer DB: ' + @rs + IIF(@t = 1, N'. [Elle ekleyin: SSAS kullanımı; paket/rapor/küp sayıları ve sürümleri]', N'. [Add manually: SSAS usage; package/report/cube counts and versions]') WHERE no = 31;

-- 32 CLR / Broker / FILESTREAM / Full-text / ML / PolyBase
DECLARE @asm nvarchar(max) = STUFF((SELECT N', ' + db + N' (' + CAST(asm AS nvarchar(10)) + N')' FROM #Per WHERE asm > 0 FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
DECLARE @brk nvarchar(max) = STUFF((SELECT N', ' + name FROM sys.databases WHERE is_broker_enabled = 1 AND database_id > 4 FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
DECLARE @fs int = (SELECT COUNT(*) FROM sys.master_files WHERE type = 2), @ft int = (SELECT ISNULL(SUM(ftc), 0) FROM #Per);
UPDATE #A SET ans = N'CLR: ' + ISNULL(LEFT(@asm, 250), IIF(@t = 1, N'yok', N'none')) + N'; Service Broker: ' + ISNULL(LEFT(@brk, 250), IIF(@t = 1, N'yok', N'none'))
    + N'; FILESTREAM: ' + CAST(@fs AS nvarchar(10)) + IIF(@t = 1, N' dosya', N' files') + N'; Full-text: ' + IIF(CAST(ISNULL(SERVERPROPERTY('IsFullTextInstalled'), 0) AS int) = 1, IIF(@t = 1, N'kurulu, ', N'installed, '), IIF(@t = 1, N'kurulu değil, ', N'not installed, ')) + CAST(@ft AS nvarchar(10)) + IIF(@t = 1, N' katalog', N' catalogs')
    + N'; PolyBase: ' + IIF(CAST(ISNULL(SERVERPROPERTY('IsPolyBaseInstalled'), 0) AS int) = 1, IIF(@t = 1, N'kurulu', N'installed'), IIF(@t = 1, N'yok', N'none'))
    + N'; ML/R/Python: ' + IIF(CAST(ISNULL(SERVERPROPERTY('IsAdvancedAnalyticsInstalled'), 0) AS int) = 1, IIF(@t = 1, N'kurulu', N'installed'), IIF(@t = 1, N'yok', N'none'))
WHERE no = 32;

-- 33 DQS / MDS / Data Collector / PBM
DECLARE @dqs int = (SELECT COUNT(*) FROM sys.databases WHERE name IN ('DQS_MAIN', 'DQS_PROJECTS', 'DQS_STAGING_DATA'));
DECLARE @mds int = (SELECT COUNT(*) FROM sys.databases WHERE name LIKE 'MDS%' OR name LIKE 'MasterDataServices%');
DECLARE @dc  int = (SELECT COUNT(*) FROM msdb.dbo.syscollector_collection_sets WHERE is_running = 1);
DECLARE @pbm int = (SELECT COUNT(*) FROM msdb.dbo.syspolicy_policies WHERE is_enabled = 1);
UPDATE #A SET ans = N'DQS: ' + IIF(@dqs > 0, IIF(@t = 1, N'var', N'yes'), IIF(@t = 1, N'yok', N'no')) + N'; MDS: ' + IIF(@mds > 0, IIF(@t = 1, N'var', N'yes'), IIF(@t = 1, N'yok', N'no'))
    + N'; Data Collector: ' + CAST(@dc AS nvarchar(10)) + IIF(@t = 1, N' çalışan küme; PBM: ', N' running sets; PBM: ') + CAST(@pbm AS nvarchar(10)) + IIF(@t = 1, N' etkin politika', N' enabled policies') WHERE no = 33;

-- 34 Database Mail / alerts / operators
DECLARE @smtp nvarchar(max) = STUFF((SELECT DISTINCT N', ' + servername FROM msdb.dbo.sysmail_server FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET partial = 1, ans = N'Database Mail: ' + IIF((SELECT value_in_use FROM sys.configurations WHERE name = 'Database Mail XPs') = 1, IIF(@t = 1, N'açık', N'on'), IIF(@t = 1, N'kapalı', N'off'))
    + IIF(@t = 1, N'; hesap: ', N'; accounts: ') + CAST((SELECT COUNT(*) FROM msdb.dbo.sysmail_account) AS nvarchar(10)) + IIF(@t = 1, N'; operatör: ', N'; operators: ') + CAST((SELECT COUNT(*) FROM msdb.dbo.sysoperators) AS nvarchar(10))
    + IIF(@t = 1, N'; alarm: ', N'; alerts: ') + CAST((SELECT COUNT(*) FROM msdb.dbo.sysalerts) AS nvarchar(10)) + N'; SMTP: ' + ISNULL(LEFT(@smtp, 200), N'-')
    + IIF(@t = 1, N'. [Elle ekleyin: yeni sunucudan SMTP erişimi]', N'. [Add manually: SMTP access from the new server]')
WHERE no = 34;

-- 35 Server-level settings
DECLARE @tf nvarchar(200) = STUFF((SELECT N', ' + CAST(TraceFlag AS nvarchar(10)) FROM #TF WHERE Global = 1 FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
DECLARE @cfg nvarchar(max) = STUFF((SELECT N', ' + name + N'=' + CAST(value_in_use AS nvarchar(20)) FROM sys.configurations
    WHERE name IN ('max degree of parallelism', 'cost threshold for parallelism', 'optimize for ad hoc workloads', 'xp_cmdshell', 'clr enabled', 'Ole Automation Procedures', 'remote access', 'backup compression default', 'Ad Hoc Distributed Queries', 'min server memory (MB)')
    FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET ans = IIF(@t = 1, N'Global trace flag: ', N'Global trace flags: ') + ISNULL(@tf, IIF(@t = 1, N'yok', N'none'))
    + IIF(@t = 1, N'; başlangıç prosedürü: ', N'; startup procedures: ') + CAST((SELECT COUNT(*) FROM master.sys.procedures WHERE is_auto_executed = 1) AS nvarchar(10))
    + IIF(@t = 1, N'; sunucu tetikleyicisi: ', N'; server triggers: ') + CAST((SELECT COUNT(*) FROM sys.server_triggers) AS nvarchar(10)) + N'; ' + ISNULL(LEFT(@cfg, 700), N'')
WHERE no = 35;

-- 36 Authentication / service accounts
SET @X = STUFF((SELECT N'; ' + servicename + N': ' + CASE WHEN @m = 1 THEN LEFT(service_account, 2) + N'****' + RIGHT(service_account, 2) ELSE service_account END FROM sys.dm_server_services FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET ans = IIF(CAST(SERVERPROPERTY('IsIntegratedSecurityOnly') AS int) = 1, IIF(@t = 1, N'Yalnızca Windows kimlik doğrulaması', N'Windows authentication only'), IIF(@t = 1, N'Karma mod (SQL + Windows)', N'Mixed mode (SQL + Windows)'))
    + IIF(@t = 1, N'; sa: ', N'; sa: ') + IIF(EXISTS (SELECT 1 FROM sys.server_principals WHERE sid = 0x01 AND is_disabled = 1), IIF(@t = 1, N'devre dışı', N'disabled'), IIF(@t = 1, N'etkin', N'enabled'))
    + IIF(@t = 1, N'; sysadmin üye sayısı: ', N'; sysadmin members: ') + CAST((SELECT COUNT(*) FROM sys.server_role_members WHERE role_principal_id = 3) AS nvarchar(10))
    + IIF(@t = 1, N'; servis hesapları: ', N'; service accounts: ') + ISNULL(@X, N'?')
WHERE no = 36;

-- 37 TDE / certificates / backup encryption
DECLARE @tde nvarchar(max) = STUFF((SELECT N', ' + name FROM sys.databases WHERE is_encrypted = 1 FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
DECLARE @cert nvarchar(max) = STUFF((SELECT N', ' + name + N' (' + CONVERT(nvarchar(10), expiry_date, 120) + N')' FROM master.sys.certificates WHERE name NOT LIKE N'##%' FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET partial = 1, ans = N'TDE: ' + ISNULL(LEFT(@tde, 300), IIF(@t = 1, N'yok', N'none')) + IIF(@t = 1, N'; master''daki sertifikalar (bitiş): ', N'; certificates in master (expiry): ') + ISNULL(LEFT(@cert, 300), IIF(@t = 1, N'yok', N'none'))
    + IIF(@t = 1, N'. [Elle ekleyin: Always Encrypted kullanımı, sertifika/anahtar yedeklerinin yeri]', N'. [Add manually: Always Encrypted usage, where certificate/key backups are kept]')
WHERE no = 37;

-- 38 Audit
SET @X = STUFF((SELECT N', ' + sa.name + N' (' + ISNULL(ds.status_desc, N'?') + N')' FROM sys.server_audits sa LEFT JOIN sys.dm_server_audit_status ds ON ds.audit_id = sa.audit_id FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET partial = 1, ans = IIF(@t = 1, N'SQL Server Audit: ', N'SQL Server Audit: ') + ISNULL(LEFT(@X, 300), IIF(@t = 1, N'yok', N'none'))
    + IIF(@t = 1, N'. [Elle ekleyin: SIEM entegrasyonu, kayıtların gittiği yer]', N'. [Add manually: SIEM integration, where the records go]')
WHERE no = 38;

-- 40 Ports
SET @X = STUFF((SELECT DISTINCT N', ' + CAST(port AS nvarchar(10)) FROM sys.dm_tcp_listener_states WHERE type_desc = 'TSQL' FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET partial = 1, ans = N'TCP: ' + ISNULL(@X, N'?') + IIF(SERVERPROPERTY('InstanceName') IS NULL, IIF(@t = 1, N' (varsayılan instance)', N' (default instance)'), IIF(@t = 1, N' (adlandırılmış instance: port dinamik olabilir, SQL Browser UDP 1434 gerekebilir)', N' (named instance: the port may be dynamic, SQL Browser UDP 1434 may be needed)'))
    + IIF(@t = 1, N'. [Elle ekleyin: yeni sunucu için güvenlik duvarı/ağ kuralları ve onay sahibi]', N'. [Add manually: firewall/network rules for the new server and the approver]')
WHERE no = 40;

-- 41 Backup policy
DECLARE @nf nvarchar(max) = STUFF((SELECT N', ' + db FROM #Bk WHERE db <> 'tempdb' AND (lastFull IS NULL OR lastFull < DATEADD(DAY, -7, GETDATE())) FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
DECLARE @nl2 nvarchar(max) = STUFF((SELECT N', ' + b.db FROM #Bk b JOIN sys.databases d ON d.name = b.db WHERE d.recovery_model_desc = 'FULL' AND d.state_desc = 'ONLINE' AND b.db <> 'tempdb' AND (b.lastLog IS NULL OR b.lastLog < DATEADD(HOUR, -24, GETDATE())) FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET partial = 1, ans = IIF(@t = 1, N'Son 7 günde full yedeği olmayan: ', N'No full backup in the last 7 days: ') + ISNULL(LEFT(@nf, 300), IIF(@t = 1, N'yok', N'none'))
    + IIF(@t = 1, N'; FULL recovery''de son 24 saatte log yedeği olmayan: ', N'; FULL recovery without a log backup in the last 24 hours: ') + ISNULL(LEFT(@nl2, 300), IIF(@t = 1, N'yok', N'none'))
    + IIF(@t = 1, N'; varsayılan sıkıştırma: ', N'; default compression: ') + IIF((SELECT value_in_use FROM sys.configurations WHERE name = 'backup compression default') = 1, IIF(@t = 1, N'açık', N'on'), IIF(@t = 1, N'kapalı', N'off'))
    + IIF(@t = 1, N'. [Elle ekleyin: saklama süresi, yedeklerin yeri, geri yükleme testi yapılıyor mu]', N'. [Add manually: retention, where backups are kept, whether restore tests are done]')
WHERE no = 41;

-- 42 System database backups
SET @X = STUFF((SELECT N', ' + db + N': ' + ISNULL(CONVERT(nvarchar(16), lastFull, 120), IIF(@t = 1, N'YEDEK YOK', N'NO BACKUP')) FROM #Bk WHERE db IN ('master', 'msdb', 'model') FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'');
UPDATE #A SET partial = 1, ans = IIF(@t = 1, N'Sistem veritabanları son full yedek: ', N'System databases last full backup: ') + ISNULL(@X, N'-')
    + IIF(@t = 1, N'. [Elle ekleyin: VM/sunucu snapshot imkanı]', N'. [Add manually: whether a VM/server snapshot is possible]')
WHERE no = 42;

-- 46 Licensing: edition and cores
UPDATE #A SET partial = 1, ans = @edition + IIF(@t = 1, N'; mantıksal CPU: ', N'; logical CPUs: ') + CAST(@cpu AS nvarchar(10)) + IIF(@t = 1, N'; yaklaşık soket: ', N'; approx. sockets: ') + CAST(@cpu / NULLIF(@ratio, 0) AS nvarchar(10))
    + IIF(@t = 1, N'. [Elle ekleyin: lisanslı çekirdek sayısı; fiziksel çekirdek sayısını altyapı ekibiyle doğrulayın]', N'. [Add manually: licensed core count; verify physical cores with the infrastructure team]')
WHERE no = 46;

-- 47 Support status (dates as of December 2026)
DECLARE @eos nvarchar(60) = CASE @major WHEN 10 THEN N'2019-07' WHEN 11 THEN N'2022-07' WHEN 12 THEN N'2024-07' WHEN 13 THEN N'2026-07' WHEN 14 THEN N'2027-10'
                                        WHEN 15 THEN N'2030-01' WHEN 16 THEN N'2033-01' WHEN 17 THEN N'2036-01' ELSE N'?' END;
DECLARE @eosOver bit = CASE WHEN @major <= 13 THEN 1 ELSE 0 END;
UPDATE #A SET partial = 1, ans = IIF(@t = 1, N'SQL Server ', N'SQL Server ') + @verName + IIF(@t = 1, N' genişletilmiş destek bitişi: ', N' extended support ends: ') + @eos
    + IIF(@eosOver = 1, IIF(@t = 1, N' (DESTEK DIŞI)', N' (OUT OF SUPPORT)'), N'')
    + IIF(@t = 1, N'. [Elle ekleyin: ESU kullanımı]', N'. [Add manually: ESU usage]')
WHERE no = 47;

------------------------------------------------------------------------------------------
-- RESULT: Answers. Paste the last two columns (Your answer, Status) into cell G2 of the "Questions" sheet.
------------------------------------------------------------------------------------------
IF @t = 1
    SELECT no AS [No (yapıştırmayın)], ISNULL(ans, N'') AS [Cevabınız],
           CASE WHEN ans IS NULL OR partial = 1 THEN N'' ELSE N'Cevaplandı' END AS [Durum]
    FROM #A ORDER BY no;
ELSE
    SELECT no AS [No (do not paste)], ISNULL(ans, N'') AS [Your answer],
           CASE WHEN ans IS NULL OR partial = 1 THEN N'' ELSE N'Answered' END AS [Status]
    FROM #A ORDER BY no;

DROP TABLE #A, #Per, #Bk, #Vol, #TF;
