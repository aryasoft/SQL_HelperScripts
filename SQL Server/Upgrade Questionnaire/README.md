# SQL Server Upgrade Soru Seti

**Türkçe** | [English](#sql-server-upgrade-questionnaire)

Bir SQL Server upgrade projesine başlamadan önce müşteriden istediğimiz bilgiyi toplar. Excel formundaki 53 sorunun büyük bölümü (sürüm, kaynaklar, uyumluluk seviyeleri, yüksek erişilebilirlik, Agent job'ları, linked server'lar, şifreleme, yedekler, bağlantı örnekleri ve daha fazlası) bu script ile otomatik doldurulur. Geriye yalnızca bir script'in bilemeyeceği iş bilgileri kalır: hedef sürüm, kabul edilebilir kesinti, uygulama sahipleri, geri dönüş planı gibi.

Script **yalnızca okur**: nesne oluşturmaz, ayar değiştirmez, kullanıcı verisine dokunmaz ve dışarıya bağlantı kurmaz. Geçici tablolar oturum kapanınca silinir.

Bu klasördeki dosyalar:

| Dosya | Amaç |
| :--- | :--- |
| `upgrade_questionnaire_collect.sql` | Sorulara otomatik cevap toplar; tek sonuç kümesi (53 satır) döndürür. Envanter için mevcut [envanter script'i](https://github.com/aryasoft/SQL_HelperScripts/tree/main/SQL%20Server/Inventory) kullanılır. |
| `SQL_Server_Upgrade_On_Soru_Seti_TR.xlsx` | Türkçe Excel formu (Başlarken, Sorular, Instance Information, Database Information, Uygulamalar). |
| `SQL_Server_Upgrade_Questionnaire_EN.xlsx` | Aynı formun İngilizce hali. |

## Gereksinimler

- `sysadmin` yetkisi önerilir. Yetki eksikse bazı cevaplar boş kalabilir (örneğin `msdb` geçmişi veya sistem görünümleri).
- SQL Server 2012 ve sonrası için yazılmıştır. Bazı bilgiler daha yeni sürüm gerektirir; eski sürümlerde boş ya da `?` görünür (ör. `ProductUpdateLevel`: yeni sürümler).
- Her instance'ta bir kez çalıştırın. Bağlantı örnekleri (hangi uygulama bağlı, hangi sürücü) anlık oturumlardan okunduğu için script'i **yoğun bir saatte** çalıştırmanızı öneririz.

## Kullanım

Süreç iki script'ten oluşur: envanteri mevcut [envanter script'i](https://github.com/aryasoft/SQL_HelperScripts/tree/main/SQL%20Server/Inventory) çıkarır, soru cevaplarını bu klasördeki script toplar.

1. Excel formunu indirin (`SQL_Server_Upgrade_On_Soru_Seti_TR.xlsx` ya da İngilizce form).
2. **Envanter:** [`sp_ServerInfoWithHelperFunctions.sql`](https://github.com/aryasoft/SQL_HelperScripts/tree/main/SQL%20Server/Inventory) dosyasını her instance'ta çalıştırın. İki sonuç döner:
   - 1. sonucu `Copy with Headers` ile kopyalayıp Excel'de **Instance Information** sayfasına, A1'e yapıştırın.
   - 2. sonucu aynı şekilde **Database Information** sayfasına, A1'e yapıştırın.
   - Birden fazla instance varsa diğerlerinin yalnızca veri satırlarını alt alta ekleyin.
3. **Cevaplar:** `upgrade_questionnaire_collect.sql` dosyasını SSMS'te açın, başındaki iki değişkeni ayarlayın ve dosyanın tamamını çalıştırın:

```sql
DECLARE @Lang          char(2) = 'TR';   -- 'TR' veya 'EN'
DECLARE @MaskSensitive bit     = 0;      -- 1 = sunucu adı ve servis hesaplarını maskeler
```

   Tek bir sonuç kümesi döner (53 satır: `No`, `Cevabınız`, `Durum`). **"Copy"** ile (başlıksız) yalnızca **son iki sütunu** (`Cevabınız`, `Durum`) kopyalayıp **Sorular** sayfasında **G2** hücresine yapıştırın. `No` sütununu yapıştırmayın.
4. **Elle tamamlama:** Sorular sayfasında **Durum sütunu boş kalan** ya da **`[Elle ekleyin: ...]`** yazan cevapları tamamlayın. Script'in bilemeyeceği sorular (hedef sürüm, kabul edilebilir kesinti, geri dönüş planı gibi) boş gelir; onları siz cevaplayın. Bilmediğiniz soru için Durum sütunundan "Bilmiyorum" seçin.
5. **Database Information** sayfasının S:U sütunlarını (hangi uygulama kullanıyor, kritiklik, silinebilir mi) ve **Uygulamalar** sayfasını elle doldurun. Script uygulama adı ve üreticisini bilemez; yalnızca anlık oturumlardaki program adlarını ipucu olarak verir.
6. Dolu formu Aryasoft'a (ya da proje ekibinize) iletin. Parola, bağlantı dizesi veya müşteri verisi içermez.

Birden fazla instance'ta cevap script'ini her birinde çalıştırın. Sorular sayfasındaki cevaplar tek bir instance'ı yansıttığı için ilk instance'ınkini yapıştırıp diğerlerinde farklı olanları elle düzeltin.

## Neyi otomatik doldurur?

| Soru bölümü | Script'in verdiği bilgi |
| :--- | :--- |
| Mevcut ortam | Sunucu adı, sürüm, edisyon, CU, işletim sistemi, sanal/fiziksel, CPU, RAM, disk doluluğu, veritabanı sayısı ve boyutu, uyumluluk seviyeleri, collation, sistem veritabanlarındaki özel nesneler, çevrimdışı veya yedeksiz veritabanları |
| Yüksek erişilebilirlik | Always On (AG ve replika sayısı), FCI, mirroring, log shipping, replikasyon |
| Uygulamalar | Anlık oturumlardaki program adları, istemci arayüzü (ODBC, SqlClient vb.), şifreli/şifresiz bağlantı sayısı, `ForceEncryption`, kullanımdan kalkmış özellik sayaçları |
| Bileşenler | Agent job sayısı ve T-SQL dışı adımlar, linked server'lar, SSISDB/ReportServer, CLR, Service Broker, FILESTREAM, Full-text, PolyBase, ML, DQS/MDS, Data Collector, PBM, Database Mail, alarm ve operatörler, trace flag ve temel `sp_configure` değerleri |
| Güvenlik | Kimlik doğrulama modu, `sa` durumu, sysadmin sayısı, servis hesapları, TDE, sertifikalar ve bitiş tarihleri, SQL Server Audit, TCP portları |
| Yedekleme | Yedeği eski olan veritabanları, log yedeği olmayan FULL recovery veritabanları, sistem veritabanı yedekleri |
| Lisans | Edisyon, mantıksal CPU ve yaklaşık soket sayısı, genişletilmiş destek bitiş tarihi |

## Elle cevaplanması gerekenler

Proje amacı, hedef sürüm, geçiş yöntemi, takvim ve kesinti toleransı, ekip, DR hedefleri (RPO/RTO), uygulama üreticisinin sürüm desteği, kritik iş akışları, düzenlemeler, geri dönüş planı, lisans modeli, test ortamı ve geçiş günü soruları script ile bulunamaz. Bunlar Sorular sayfasında boş gelir.

## Maskeleme

`@MaskSensitive = 1` yaparsanız sunucu adı ve servis hesapları kısmen gizlenir (`SQ****01`). Veritabanı adları maskelenmez, çünkü Excel'in Veritabanları sayfası bunları gerektirir; paylaşmadan önce kontrol edin. Serbest metin alanları (ör. job adları, program adları) maskelenmez.

## Notlar

- Script SQL Server 2025 (17.0.4055.5) üzerinde Türkçe ve İngilizce modda, maskeli ve maskesiz denenmiştir. Daha eski sürümlerde, AG/FCI kurulu veya `sysadmin` olmayan bir hesapla denenmemiştir; önce production dışı bir ortamda çalıştırın.
- Destek bitiş tarihleri Aralık 2026 itibarıyla Microsoft yaşam döngüsü politikasından alınıp koda sabit yazılmıştır. Güncel tarihler için Microsoft yaşam döngüsü sayfasına bakın.
- Anlık oturum ve bağlantı bilgileri script çalıştığı andaki durumu gösterir; seyrek çalışan uygulamalar görünmeyebilir. Yoğun bir saatte çalıştırın ve uygulama sahipleriyle karşılaştırın.
- Deprecated özellik sayaçları instance yeniden başladığından beri biriktiğinden, yakın zamanda yeniden başlatılmış bir instance'ta eksik kalabilir.
- `sqlcmd` ile çalıştırıyorsanız dosyayı UTF-8 olarak okutun (`-f 65001`); SSMS'te sorun olmaz.

## Lisans

[MIT Lisansı](../../LICENSE) ile yayımlanmıştır (deponun kök dizinindeki `LICENSE` dosyasına bakın).

[Aryasoft](https://aryasoft.com) tarafından geliştirilmektedir. Arka plan ve sorular: [SQL Server upgrade soru seti](https://aryasoft.com/tr/blog/sql-server-upgrade-soru-seti/).

---

# SQL Server Upgrade Questionnaire

[Türkçe](#sql-server-upgrade-soru-seti) | **English**

Collects the information we ask a customer for before a SQL Server upgrade project. Most of the 53 questions in the Excel form (version, resources, compatibility levels, high availability, Agent jobs, linked servers, encryption, backups, connection samples and more) are filled in automatically by this script. What is left is the business information a script cannot know: target version, acceptable downtime, application owners, the rollback plan and so on.

The script is **read-only**: it creates no objects, changes no settings, does not touch user data and makes no outbound connections. Temp tables are dropped when the session ends.

Files in this folder:

| File | Purpose |
| :--- | :--- |
| `upgrade_questionnaire_collect.sql` | Collects automatic answers to the questions; returns one result set (53 rows). The inventory comes from the existing [inventory script](https://github.com/aryasoft/SQL_HelperScripts/tree/main/SQL%20Server/Inventory). |
| `SQL_Server_Upgrade_On_Soru_Seti_TR.xlsx` | Turkish Excel form (Başlarken, Sorular, Instance Information, Database Information, Uygulamalar). |
| `SQL_Server_Upgrade_Questionnaire_EN.xlsx` | The same form in English. |

## Requirements

- `sysadmin` is recommended. Without it some answers may be blank (for example `msdb` history or system views).
- Written for SQL Server 2012 and later. Some information needs a newer version and shows blank or `?` on older ones (for example `ProductUpdateLevel`: newer builds).
- Run it once per instance. Connection samples (which application connects, which driver) come from current sessions, so we recommend running it at a **busy hour**.

## Usage

The process uses two scripts: the existing [inventory script](https://github.com/aryasoft/SQL_HelperScripts/tree/main/SQL%20Server/Inventory) produces the inventory, and the script in this folder collects the question answers.

1. Download the Excel form (`SQL_Server_Upgrade_Questionnaire_EN.xlsx` or the Turkish form).
2. **Inventory:** run [`sp_ServerInfoWithHelperFunctions.sql`](https://github.com/aryasoft/SQL_HelperScripts/tree/main/SQL%20Server/Inventory) on every instance. It returns two results:
   - Copy result 1 with `Copy with Headers` and paste it into the **Instance Information** sheet at A1.
   - Paste result 2 the same way into the **Database Information** sheet at A1.
   - With several instances, append only the data rows of the others below.
3. **Answers:** open `upgrade_questionnaire_collect.sql` in SSMS, set the two variables at the top and run the whole file:

```sql
DECLARE @Lang          char(2) = 'EN';   -- 'TR' or 'EN'
DECLARE @MaskSensitive bit     = 0;      -- 1 = mask the server name and service accounts
```

   One result set comes back (53 rows: `No`, `Your answer`, `Status`). Use **"Copy"** (without headers), copy only the **last two columns** (`Your answer`, `Status`) and paste them into cell **G2** of the **Questions** sheet. Do not paste the `No` column.
4. **Complete by hand:** on the Questions sheet complete answers whose **Status is blank** or that say **`[Add manually: ...]`**. Questions a script cannot know (target version, acceptable downtime, rollback plan, and so on) come back empty; answer those yourself. For anything you do not know pick "Unknown" in the Status column.
5. Fill in columns S:U of the **Database Information** sheet (which application uses it, criticality, removable) and the **Applications** sheet by hand. The script cannot know application names or vendors; it only gives program names from current sessions as a hint.
6. Send the completed form to Aryasoft (or your project team). It contains no passwords, connection strings or customer data.

With several instances run the answers script on each. The answers on the Questions sheet describe one instance only, so paste the first instance's answers and fix by hand where others differ.

## What does it fill in automatically?

| Question section | Information the script returns |
| :--- | :--- |
| Current environment | Server name, version, edition, CU, operating system, virtual/physical, CPU, RAM, disk usage, database count and size, compatibility levels, collation, custom objects in system databases, offline or un-backed-up databases |
| High availability | Always On (AG and replica counts), FCI, mirroring, log shipping, replication |
| Applications | Program names in current sessions, client interface (ODBC, SqlClient, etc.), encrypted/unencrypted connection counts, `ForceEncryption`, deprecated-feature counters |
| Components | Agent job count and non-T-SQL steps, linked servers, SSISDB/ReportServer, CLR, Service Broker, FILESTREAM, Full-text, PolyBase, ML, DQS/MDS, Data Collector, PBM, Database Mail, alerts and operators, trace flags and key `sp_configure` values |
| Security | Authentication mode, `sa` state, sysadmin count, service accounts, TDE, certificates and expiry dates, SQL Server Audit, TCP ports |
| Backup | Databases with stale backups, FULL-recovery databases without log backups, system database backups |
| Licensing | Edition, logical CPUs and approximate sockets, extended support end date |

## What you must answer yourself

Project goals, target version, migration method, schedule and downtime tolerance, the team, DR targets (RPO/RTO), the application vendor's version support, critical workflows, regulations, the rollback plan, the licensing model, the test environment and cutover-day questions cannot be found by a script. They come back empty on the Questions sheet.

## Masking

With `@MaskSensitive = 1` the server name and service accounts are partly hidden (`SQ****01`). Database names are not masked because the Excel Databases sheet needs them; review the output before sharing. Free-text values (for example job names, program names) are not masked.

## Notes

- The script was tested on SQL Server 2025 (17.0.4055.5) in Turkish and English mode, masked and unmasked. It was not tested on older versions, with an AG/FCI installed, or with a non-`sysadmin` account; try it in a non-production environment first.
- Support end dates are hard-coded from the Microsoft lifecycle policy as of December 2026. Check the Microsoft lifecycle pages for current dates.
- Session and connection information is a snapshot of the moment the script runs; rarely used applications may not appear. Run it at a busy hour and compare with the application owners.
- Deprecated-feature counters accumulate since the last restart, so a recently restarted instance may show incomplete data.
- If you run it with `sqlcmd`, read the file as UTF-8 (`-f 65001`); SSMS needs nothing special.

## License

Released under the [MIT License](../../LICENSE) (see the `LICENSE` file in the repository root).

Developed by [Aryasoft](https://aryasoft.com). Background and the questions: [SQL Server upgrade questionnaire](https://aryasoft.com/blog/sql-server-upgrade-questionnaire/).
