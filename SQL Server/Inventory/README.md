# SQL Server Envanter Script'i

**Türkçe** | [English](#sql-server-inventory)

Bir SQL Server ortamına teklif vermek, onu devralmak ya da taşımak için gereken bilgiyi toplar: instance yapılandırması, kaynaklar, servis hesapları, Agent job'ları, yüksek erişilebilirlik ve yedek ile CHECKDB tarihlerini içeren veritabanı listesi. Yalnızca sunucu ve sistem görünümlerini okur; kullanıcı verisine dokunmaz ve hiçbir ayarı değiştirmez.

Bu klasördeki dosyalar:

| Dosya | Amaç |
| :--- | :--- |
| `sp_ServerInfoWithHelperFunctions.sql` | Yardımcı fonksiyonları ve iki prosedürü oluşturur, ardından bir kez çalıştırır. |
| `Sample SQL Inventory.xlsx` | Maskeli çıktıyla doldurulmuş örnek Excel dosyası (her prosedür için bir sayfa, toplam iki sayfa). |

## Script'in oluşturduğu nesneler

Tüm nesneler `master` veritabanında oluşturulur.

| Nesne | Tür | Amaç |
| :--- | :--- | :--- |
| `sp_ServerInfo` | Prosedür | Instance başına bir satır: sürüm, edisyon, CU, bellek, CPU, MaxDOP, çalışma süresi, collation, servis hesapları, IFI, IP adresleri, işletim sistemi, bellek modeli, kimlik doğrulama modu, sysadmin sayısı, cost threshold, tempdb dosyaları, FCI/AG, Agent job'ları ve başarısız job'lar, linked server'lar, replikasyon, log shipping, SSISDB/SSRS, genişletilmiş destek bitişi. |
| `sp_DatabaseInfo` | Prosedür | Veritabanı başına bir satır: durum, recovery model, uyumluluk düzeyi, collation, veri ve log boyutu (GB), TDE, AG üyeliği, auto close, auto shrink, page verify, son full ve log yedeği, son başarılı CHECKDB. |
| `fn_format_number`, `fn_friendly_age`, `fn_friendly_size`, `fn_friendly_time` | Fonksiyon | Biçimlendirme yardımcıları. |
| `fn_mask_value` | Fonksiyon | Sunucu adı, hesap ve IP adresini maskeler. |

Instance'ta Availability Group varsa `sp_ServerInfo` replica'ları ek bir sonuç olarak döndürür. `@SampleSeconds` sıfırdan büyükse saniyedeki toplu istek (batch) ve transaction sayısı örneğini de verir.

## Gereksinimler

- `sysadmin` yetkisi (script `master` içinde nesne oluşturur ve `msdb` okur).
- SQL Server 2012 ve sonrası. Bazı sütunlar daha yeni bir sürüm gerektirir; eski sürümlerde `n/a` görünür ya da boş kalır (işletim sistemi: 2017+, bellek modeli: 2016 SP1+, instant file initialization: 2016 SP1+).

## Çalıştırmadan önce

Script yukarıdaki nesneleri uyarı vermeden silip yeniden oluşturur. Bu adlarda nesne olup olmadığını kontrol edin:

```sql
USE master;
GO
SELECT name, type_desc, create_date
FROM sys.objects
WHERE name IN (N'fn_format_number', N'fn_friendly_age', N'fn_friendly_size',
               N'fn_friendly_time', N'fn_mask_value',
               N'sp_ServerInfo', N'sp_DatabaseInfo');
```

Sonuç boş dönmelidir. Boş değilse, o nesnelerin nereden geldiğini öğrenmeden script'i çalıştırmayın.

## Kullanım

`sp_ServerInfoWithHelperFunctions.sql` dosyasını SSMS'te `master` seçiliyken açıp çalıştırın. Düzenlemeniz gereken tek yer dosyanın son satırlarıdır:

```sql
DECLARE @MaskSensitive bit = 0, @SampleSeconds smallint = 0, @CleanupObjects bit = 0;
exec master.dbo.sp_ServerInfo @MaskSensitive = @MaskSensitive, @SampleSeconds = @SampleSeconds;
exec master.dbo.sp_DatabaseInfo @MaskSensitive = @MaskSensitive, @CleanupObjects = @CleanupObjects;
```

| Parametre | Varsayılan | Anlamı |
| :--- | :--- | :--- |
| `@MaskSensitive` | `0` | `1` sunucu adı, IP adresi, servis hesabı, veritabanı adı ve replica adlarını maskeler. |
| `@SampleSeconds` | `0` | Sıfırdan büyükse o süre boyunca saniyedeki toplu istek ve transaction sayısını örnekler. Yoğun saatte çalıştırın, örneğin `60`. |
| `@CleanupObjects` | `0` | `1` son sonuç döndükten sonra script'in oluşturduğu tüm nesneleri siler. |

Nesneler oluştuktan sonra prosedürleri doğrudan da çağırabilirsiniz:

```sql
USE master;
GO
EXEC master.dbo.sp_ServerInfo;
EXEC master.dbo.sp_DatabaseInfo;

-- maskeli çıktı
EXEC master.dbo.sp_ServerInfo @MaskSensitive = 1;
EXEC master.dbo.sp_DatabaseInfo @MaskSensitive = 1;

-- yoğun saatte iş yükü örneği, ardından her şeyi sil
EXEC master.dbo.sp_ServerInfo @MaskSensitive = 1, @SampleSeconds = 60;
EXEC master.dbo.sp_DatabaseInfo @MaskSensitive = 1, @CleanupObjects = 1;
```

`@CleanupObjects = 1` kullanırken `sp_ServerInfo`'yu `sp_DatabaseInfo`'dan önce çalıştırın; temizlik iki prosedürü de siler.

## Maskeleme

| Değer | Maskesiz | Maskeli |
| :--- | :--- | :--- |
| Sunucu adı | `SQLPROD01` | `SQ****01` |
| IP adresi | `192.168.10.25` | `xxx.xxx.10.25` |
| Servis hesabı | `CONTOSO\svc_sqlengine` | `CO****SO\sv****ne` |
| Veritabanı adı | `ERPSATIS` | `ER****IS` |
| Instance adı | `ERP` | `ERP` (maskelenmez) |

Beş ve üzeri karakterli sunucu ve hesap adlarında ilk ve son iki karakter görünür. Üç ve dört karakterli adlarda iki yanda birer karakter kalır, daha kısa adlar tamamen gizlenir. `NT SERVICE` ve `NT AUTHORITY` hesapları maskelenmez. `sp_ServerInfo` çıktısındaki `Masked` sütunu çıktının maskeli alınıp alınmadığını gösterir. Çıktıyı paylaşmadan önce gözden geçirin: job adları gibi serbest metinler maskelenmez.

## Excel'de envanter oluşturma

`Sample SQL Inventory.xlsx` iki sayfadan oluşur:

- **Instance Information**: `sp_ServerInfo` sonucunu yapıştırın, instance başına bir satır.
- **Database Information**: `sp_DatabaseInfo` sonucunu yapıştırın, veritabanı başına bir satır.

İki sonuç da `Physical_name` ve `Instance_name` ile başlar; bu yüzden çok sayıda instance'ın satırları aynı sayfada alt alta durabilir. İlk instance'ta sonucu başlıklarıyla kopyalayın (SSMS'te `Copy with Headers`), diğerlerinde yalnızca veri satırlarını yapıştırın. Yedek ya da CHECKDB tarihinde `NULL` görmek, instance geçmişinde kayıt olmadığı anlamına gelir.

Çok sayıda instance'ta çalıştırmak için `instances.txt` dosyasına her satıra bir instance adı yazın ve `sqlcmd` ile döngüye alın:

```powershell
Get-Content .\instances.txt | ForEach-Object {
    $file = ".\inventory_" + ($_ -replace '[\\:,]', '_') + ".txt"
    sqlcmd -S $_ -E -C -d master -i .\sp_ServerInfoWithHelperFunctions.sql -o $file
}
```

Döngüyü başlatmadan önce script dosyasının son satırlarında `@CleanupObjects = 1` (gerekirse `@MaskSensitive = 1`) yapın.

## Temizlik

`@CleanupObjects = 1` her şeyi siler. Nesneleri elle silmek için:

```sql
USE master;
GO
DROP PROCEDURE IF EXISTS dbo.sp_ServerInfo;
DROP PROCEDURE IF EXISTS dbo.sp_DatabaseInfo;
DROP FUNCTION IF EXISTS dbo.fn_format_number;
DROP FUNCTION IF EXISTS dbo.fn_friendly_age;
DROP FUNCTION IF EXISTS dbo.fn_friendly_size;
DROP FUNCTION IF EXISTS dbo.fn_friendly_time;
DROP FUNCTION IF EXISTS dbo.fn_mask_value;
```

## Notlar

- Script sunucudan dışarıya bağlantı kurmaz ve hiçbir yere veri göndermez. Çalışırken `##TMP` adlı global geçici tablo kullanır ve sonunda siler.
- `sp_ServerInfo` içindeki destek bitiş tarihleri, Aralık 2026 itibarıyla Microsoft yaşam döngüsü politikasından alınıp koda sabit yazılmıştır. Güncel tarihler için Microsoft yaşam döngüsü sayfasına bakın.
- AG replica çıktısı ve cluster düğümü maskeleme, gerçek bir Availability Group ya da failover cluster gerektirir; her topolojide denenmemiştir.
- Script'i önce production dışı bir ortamda deneyin.

## Lisans

[MIT Lisansı](../../LICENSE) ile yayımlanmıştır (deponun kök dizinindeki `LICENSE` dosyasına bakın).

[Aryasoft](https://aryasoft.com) tarafından geliştirilmektedir. Arka plan ve müşterilerden istediğimiz envanter: [SQL Server envanter rehberi](https://aryasoft.com/tr/blog/sql-server-envanter-cikarma/).

---

# SQL Server Inventory

[Türkçe](#sql-server-envanter-scripti) | **English**

Collects the information needed to size, quote or take over a SQL Server environment: instance configuration, resources, service accounts, Agent jobs, high availability, and a per-database list with backup and CHECKDB dates. It only reads server and system views, so it does not touch user data and does not change any setting.

Files in this folder:

| File | Purpose |
| :--- | :--- |
| `sp_ServerInfoWithHelperFunctions.sql` | Creates the helper functions and the two procedures, then runs them once. |
| `Sample SQL Inventory.xlsx` | A sample workbook filled with masked output (two sheets, one per procedure). |

## What the script creates

Everything is created in the `master` database.

| Object | Type | Purpose |
| :--- | :--- | :--- |
| `sp_ServerInfo` | Procedure | One row per instance: version, edition, CU, memory, CPU, MaxDOP, uptime, collation, service accounts, IFI, IP addresses, OS, memory model, authentication mode, sysadmin count, cost threshold, tempdb files, FCI/AG, Agent jobs and failed jobs, linked servers, replication, log shipping, SSISDB/SSRS, end of extended support. |
| `sp_DatabaseInfo` | Procedure | One row per database: state, recovery model, compatibility level, collation, data and log size (GB), TDE, AG membership, auto close, auto shrink, page verify, last full and log backup, last good CHECKDB. |
| `fn_format_number`, `fn_friendly_age`, `fn_friendly_size`, `fn_friendly_time` | Functions | Formatting helpers. |
| `fn_mask_value` | Function | Masks host names, accounts and IP addresses. |

`sp_ServerInfo` also returns the availability group replicas as an extra result when the instance has availability groups, and a workload sample (batch requests/sec and transactions/sec) when `@SampleSeconds` is greater than 0.

## Requirements

- `sysadmin` permission (the script creates objects in `master` and reads `msdb`).
- SQL Server 2012 or later. Some columns need a newer version and show `n/a` or stay empty on older builds (operating system: 2017+, memory model: 2016 SP1+, instance file initialization: 2016 SP1+).

## Before you run it

The script drops and re-creates the objects listed above without a warning. Check that none of those names is already in use:

```sql
USE master;
GO
SELECT name, type_desc, create_date
FROM sys.objects
WHERE name IN (N'fn_format_number', N'fn_friendly_age', N'fn_friendly_size',
               N'fn_friendly_time', N'fn_mask_value',
               N'sp_ServerInfo', N'sp_DatabaseInfo');
```

The result should be empty. If it is not, do not run the script until you know where those objects come from.

## Usage

Open `sp_ServerInfoWithHelperFunctions.sql` in SSMS with `master` selected and run it. The last lines are the only place you need to edit:

```sql
DECLARE @MaskSensitive bit = 0, @SampleSeconds smallint = 0, @CleanupObjects bit = 0;
exec master.dbo.sp_ServerInfo @MaskSensitive = @MaskSensitive, @SampleSeconds = @SampleSeconds;
exec master.dbo.sp_DatabaseInfo @MaskSensitive = @MaskSensitive, @CleanupObjects = @CleanupObjects;
```

| Parameter | Default | Meaning |
| :--- | :--- | :--- |
| `@MaskSensitive` | `0` | `1` masks host names, IP addresses, service accounts, database names and replica names. |
| `@SampleSeconds` | `0` | A value above 0 also samples batch requests/sec and transactions/sec for that many seconds. Run it at peak hours, for example `60`. |
| `@CleanupObjects` | `0` | `1` drops every object the script created after the last result is returned. |

After the objects exist you can call the procedures directly:

```sql
USE master;
GO
EXEC master.dbo.sp_ServerInfo;
EXEC master.dbo.sp_DatabaseInfo;

-- masked output
EXEC master.dbo.sp_ServerInfo @MaskSensitive = 1;
EXEC master.dbo.sp_DatabaseInfo @MaskSensitive = 1;

-- workload sample at peak hours, then remove everything
EXEC master.dbo.sp_ServerInfo @MaskSensitive = 1, @SampleSeconds = 60;
EXEC master.dbo.sp_DatabaseInfo @MaskSensitive = 1, @CleanupObjects = 1;
```

Run `sp_ServerInfo` before `sp_DatabaseInfo` when you use `@CleanupObjects = 1`, because the cleanup removes both procedures.

## Masking

| Value | Plain | Masked |
| :--- | :--- | :--- |
| Host name | `SQLPROD01` | `SQ****01` |
| IP address | `192.168.10.25` | `xxx.xxx.10.25` |
| Service account | `CONTOSO\svc_sqlengine` | `CO****SO\sv****ne` |
| Database name | `ERPSATIS` | `ER****IS` |
| Instance name | `ERP` | `ERP` (not masked) |

Host names and account parts of five or more characters keep the first and last two characters. Names of three or four characters keep one character on each side, shorter names are fully masked. `NT SERVICE` and `NT AUTHORITY` accounts are not masked. The `Masked` column of `sp_ServerInfo` shows whether the output was masked. Review the output before sharing it: job names and similar free text are not masked.

## Building an inventory in Excel

`Sample SQL Inventory.xlsx` has two sheets:

- **Instance Information**: paste the `sp_ServerInfo` result, one row per instance.
- **Database Information**: paste the `sp_DatabaseInfo` result, one row per database.

Both results start with `Physical_name` and `Instance_name`, so rows from many instances can be stacked in the same sheet. For the first instance copy the result with headers (`Copy with Headers` in SSMS); for the others paste only the data rows. A `NULL` backup or CHECKDB date means there is no record in the instance history.

To run it on many instances, put one instance name per line in `instances.txt` and loop with `sqlcmd`:

```powershell
Get-Content .\instances.txt | ForEach-Object {
    $file = ".\inventory_" + ($_ -replace '[\\:,]', '_') + ".txt"
    sqlcmd -S $_ -E -C -d master -i .\sp_ServerInfoWithHelperFunctions.sql -o $file
}
```

Set `@CleanupObjects = 1` (and `@MaskSensitive = 1` if needed) in the last lines of the script file before starting the loop.

## Cleanup

`@CleanupObjects = 1` removes everything. To remove the objects by hand:

```sql
USE master;
GO
DROP PROCEDURE IF EXISTS dbo.sp_ServerInfo;
DROP PROCEDURE IF EXISTS dbo.sp_DatabaseInfo;
DROP FUNCTION IF EXISTS dbo.fn_format_number;
DROP FUNCTION IF EXISTS dbo.fn_friendly_age;
DROP FUNCTION IF EXISTS dbo.fn_friendly_size;
DROP FUNCTION IF EXISTS dbo.fn_friendly_time;
DROP FUNCTION IF EXISTS dbo.fn_mask_value;
```

## Notes

- The script does not connect to anything outside the server and sends no data anywhere. It uses a global temporary table, `##TMP`, while it runs and drops it at the end.
- The end-of-support dates in `sp_ServerInfo` are hard-coded from the Microsoft lifecycle policy as of December 2026. Check the Microsoft lifecycle page for current dates.
- AG replica output and cluster-node masking depend on a real availability group or failover cluster and have not been exercised on every topology.
- Test the script in a non-production environment first.

## License

Released under the [MIT License](../../LICENSE) (see the `LICENSE` file at the root of this repository).

Maintained by [Aryasoft](https://aryasoft.com). Background and the inventory we ask from customers: [SQL Server inventory guide](https://aryasoft.com/tr/blog/sql-server-envanter-cikarma/) (Turkish).
