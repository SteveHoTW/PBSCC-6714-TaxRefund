# PBSCC-6709 工作包E:退稅功能

> 最後修訂:2026-12-09 02:56

- 負責人:Will
- 交付階段:Payment Mgmt Phase 5;做在 PBSC,與 AP 這邊的 A、D 沒有程式先後(分工總表 §4)
- 相依:T8 讀 B 建的會計月份表 `C_PM_AccountingPeriod`(DEV 有資料即可,不用等 B 的程式合併);共用類別 `ExportPaymentDateService` 要先由 Will 開獨立的小 PR、Steve 合進 master(§3)。其他只讀 PBSC 既有的表(`PO_BOL`、`PO_HEADER`、`PO_INVOICE_HEADER`、`PO_INVOICE_DETAIL`、`PO_VENDOR_RATES`、`VENDOR`、`TaxRate`、`SystemParameter`、轉艙用的出貨與包裝表、`B_Customs_Declaration_Summary`)。例外:T6 會代為補上 `VENDOR.CompanyTaxId` 的空白值並寫 `CAPLogs`(§2.2 末段)
- 阻擋:C 的 R～X 欄要等本包的表有資料;C 計算 GP 欄時要用本包的應退稅額(S)
- 行號基準:2026-11-16 讀到的本機檔案。後端 `D:\Source Code\WEB\PBSC.CAP.WebApi\`、發票匯入程式 `D:\Source Code\AEP\InvoiceImporter\`、前端樣本 `D:\git\ContainerArrangement-Frontend\`、PBSC 站台 `D:\Source Code\WEB\ProductionPBSC\`。本文的相對路徑,後端以 `D:\Source Code\WEB\PBSC.CAP.WebApi\` 為根;其他 repo 的檔案寫完整位置
- 範圍:在 PBSC 新增退稅功能:PBSC Web API 的退稅端點與 CAPBARBELL 的九張自有資料表、一個獨立的 React 前端與 PBSC 入口頁。每張 BOL 一張退稅單(用 PBSC 的工廠發票計算)、收到退稅款後上傳稅局申報表一次登錄申報與入帳,實際退稅記在 BOL × 工廠,同一張 BOL 的工廠可以分在不同批次入帳、入帳後稅局補退款項的補款登錄、仿大胖子表 `2015-2024` 頁籤的三層查詢頁、備查文件、月結凍結
- 母方針(只供追溯,開工不必讀):`D:\Claude Cowork\BQL\Payment Mgmt\docs\架構調整結論-PaymentMgmt.md` §1、§2「E」(做在哪裡、資料從哪裡來,以它為準);`D:\Claude Cowork\BQL\Payment Mgmt\docs\Phase5_退稅功能_實作細節.md` §二-6、§三～§十(業務規則;其中做在 AP 站台的寫法已不適用)
- 查證標記:〔查證〕= 2026-11-16 直接打開該檔讀到;〔代理〕= 由搜尋代理讀程式回報,沒有逐行複核,照做前自己打開確認;〔推導〕= 由查證事實推出、沒有直接驗證。§2.5 對申報表檔案的查證,寧波格式是 2026-11-09 做的、天津格式是 2026-11-24 做的,該節另有說明;§2.4 工廠發票幣別、§2.2 `INV_NO` 唯一、§2.2 幣別欄位的長度這三項是 2026-11-24 在正式站查的,該處另有說明

## 1. 這包要做什麼

- 業務目的:出口公司向中國稅局申報出口退稅,現在靠 Excel 大胖子表 R～X 欄人工維護。這包把退稅搬進 PBSC,CoverSheet II 報表(C 包)直接讀這裡的資料。
- 這包負責:退稅的資料表、PBSC Web API 的退稅端點、每天凌晨建單與檢查草稿的排程、退稅的 React 前端與 PBSC 入口、上傳 Ellyn 從稅局系統下載的申報表並登錄入帳、備查文件、月結凍結。本包只做登錄與追蹤,不產生會計分錄。
- 全部做完,使用者看到:
  - PBSC 選單 C → C.Accounting 底下多一個 Tax Refund,點了開新分頁進退稅頁;一定要先選出口公司(Company,選項顯示 `NBZH ( CAP-NB )`、`TJZHJ ( CAP-TJ )`、`TJZYJ ( CAP-TJZYJ )`)才查得到資料。
  - 查詢頁仿大胖子表 `2015-2024` 頁籤分三層:第一層一個出口月份一列(出口報關數、已退稅報關數、應退、已申報、已退、未退、差異);展開一個月份,看它分到的各次申報;點報關數打開 BOL 清單看單張 BOL,再往下看申報表逐列資料。
  - 每張 BOL 一張退稅單,由系統每天凌晨自動建立;草稿與部分已退裡還沒入帳的工廠每天自動重算(畫面上沒有建單與重算按鈕),退稅率、應退稅額、出口起算付款日、預計退稅日都已算好;資料不全(取不到退稅率、增值稅率或付款條件)算不出來的,照樣有退稅單,那幾格空白並以警示色標示。退稅單的幣別跟著工廠發票,畫面的金額欄依幣別顯示;目前三家出口公司都是人民幣,顯示 ¥。
  - 收到退稅款後上傳稅局申報表(一次可多個批次):系統讀出申報年月、申報批次與可退稅金額,依報關單號帶出 CAP#、依供货方纳税号對到工廠,帶不出的由使用者輸入或選擇、系統檢查;一張報關單對到兩個 CAP# 時依工廠自動分,兩張 BOL 都有同一家工廠時由使用者選 CAP#。使用者逐列確認實際退稅金額(預設等於可退税额),填申報日與入帳日(都不能晚於今天)後確認入帳。差異依 CAP# 與工廠歸到 BOL × 工廠,只算已入帳的工廠,超過容許值的有底色。
  - 入帳後稅局又補退款項時(例如少收、補件後補退),不重新上傳申報表:有工廠已入帳的單,在 BOL 清單視窗的「補款」欄登錄補款日(不能晚於今天)、金額、說明;系統把金額分給實退少於應退的已入帳工廠(差額大的先補),超過的掛在 BOL,實際退稅額與差異跟著重算;補款金額不設上限,補超過少收的差額時差異變成正數,超過容許值的有底色。稅局沒有補退的,差異就留在退稅單。
  - 退稅單明細(標題是 CAP#):看這張 BOL 的工廠發票(納入的,與目前不符合條件的);可上傳出口報關文件與提單。
  - 關帳以後,申報日或入帳日在關帳日當天與以前的批次不能再異動;補款日在關帳日當天與以前的補款也不能新增或取消。

## 2. 先知道的事

先讀分工總表 §2.1 工作環境最後一段「資料庫與執行」(不准連正式機、測試機的埠、建表腳本放哪裡)、§2.2 新表慣例、§2.3 前半段(BOL 與發票在 PBSC 的哪些表;匯入歷史那部分本包用不到)、§2.8 報表欄位的來源、§2.10 會計月份(本包用它把 BOL 歸到出口月份)、§2.11 出口起算付款日、§2.12 C、E 的開發環境(原始碼、工具、寫法守則、推送與 PR、DEV 測試鎖不適用)。以下只寫這包才用到的。

### 2.1 名詞

- 退稅單:一張 BOL 一張(作廢的不算),記這張 BOL 的退稅計算與進度。表 `C_PM_TaxRefund`。底下每家工廠一列工廠層(`C_PM_TaxRefund_Factory`),實際退稅記在工廠層。
- 工廠層(BOL × 工廠):一張退稅單 × 一家工廠一列。工廠取納入發票的 `VENDOR_NO`;轉艙取原進倉工廠(原進倉工廠發票的 `VENDOR_NO`)。每家工廠有自己的申報批次、申報日、實際退稅日、實際退稅額、差異。工廠層的 `BatchUID` 有值就是「已入帳的工廠」。
- 供货方纳税号:進貨明細上開增值稅發票那家工廠的統一社會信用代碼(寧波格式的欄名是「供货方纳税人识别号」,§2.5)。用 PBSC 廠商主檔 `VENDOR.CompanyTaxId`(Vendor IV General 頁的 Company Tax ID)對到工廠;不另建對照表、不分出口公司。
- 工廠發票:PBSC 的 `PO_INVOICE_HEADER`,`TYPE = 'FACTORY'`。`BOL_NO` 是表頭欄位,一張發票只屬於一張 BOL〔查證〕(`D:\Source Code\AEP\InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Data\PBSCContext.cs` 的 `GetInvoiceInfo`,第 311-315 行以 `PO_BOL.BOL_NO = PO_INVOICE_HEADER.BOL_NO` 串接),所以依 BOL 加總時金額不會重複。
- 納入的工廠發票:退稅單用來算金額的工廠發票,篩法見 §2.4。每張的快照存在 `C_PM_TaxRefund_Invoice`。
- 申報表:Ellyn 在稅局的「出口退稅申報系統」申報後下載的兩張 .xls,同一批次各一張;版面依稅務局不同,目前有寧波、天津兩種(§2.5):
  - 「外贸企业出口退税进货明细申报表」(以下稱進貨明細):有每張增值稅發票的可退稅額。
  - 「外贸企业出口退税出口明细申报表」(以下稱出口明細):有出口報關單號。
- 申報批次:一次申報。以申報年月與申報批次兩個值識別,例如 `202609` 與 `001`;資料表與畫面都分兩欄,和檔名的【202609-001】一致。一個批次涵蓋上千列明細、上百張報關單,也就是很多張 BOL。同一張 BOL 的不同工廠可以在不同批次。表 `C_PM_TaxRefund_Batch`。
- CAP#:`PO_BOL.EXPORT_REFERENCE`。畫面上用 CAP# 代表一張 BOL。
- 关联号:17 碼 = 申报年月 6 碼 + 批次 3 碼 + 序號 8 碼。進貨明細與出口明細靠它對應;一個关联号可以有好幾列進貨。
- 報關單號:出口明細的「出口货物报关单号」是 21 碼 = 報關單號 18 碼 + 項號 3 碼。前 18 碼拿去對 PBSC 的 `B_Customs_Declaration_Summary.CustomNO`。
- 三個金額(幣別都是這張退稅單的 `Currency`,也就是納入發票的幣別,§2.4;目前三家出口公司都是人民幣):
  - 應退稅額(Excel S 欄,欄位 `RefundAmountExpected`):建單時用工廠發票金額算出來的。
  - 申報退稅額(欄位 `DeclaredRefundAmount`):工廠層是申報表上對到這張 BOL 這家工廠的進貨明細「可退税额」加總;退稅單是已入帳工廠的加總。批次層的申報退稅額是這個批次進貨明細「可退税额」的加總;寧波格式的申報表表頭另有「申报退税额」,兩者要相等(§2.5)。
  - 實際退稅額(Excel W 欄,欄位 `ActualRefundAmount`):工廠層 = 這家工廠名下各列申報明細的實際退稅金額加總 + 分到這家工廠的有效補款;退稅單 = 已入帳工廠的加總 + 掛在 BOL 的有效補款(`C_PM_TaxRefund_Supplement` 中 `Status = 1` 的 `Amount`;沒有補款就是明細加總)。每一列的實際退稅金額在入帳登錄時記錄,預設等於該列可退税额,使用者依銀行實收修改。
- 補款:有工廠已入帳的單,稅局之後又補退的款項(例如少收、稅局要求補件後補退)。不重新上傳申報表,也不動原批次;一次補款依分配寫成幾列(分到某家工廠,或掛在 BOL),共用一個補款編號,記補款日、金額、說明。表 `C_PM_TaxRefund_Supplement`。有效補款會加進實際退稅額,差異跟著重算;實際退稅日(Excel V 欄)維持各工廠的入帳日,補款日另外記(T10)。補款合計(有效補款的金額加總)與最近補款日都不另存欄位,要用時從補款表算(§2.2)。
- 兩個事件:「申報」(申報日 + 申報退稅額)與「入帳」(實際退稅日 + 實際退稅額),以工廠為單位,各帶自己的日期。使用者收到退稅款後才上傳申報表,所以兩個事件在同一次登錄寫入,兩個日期都由使用者填,都不能晚於今天(§2.8)。
- 出口月份:BOL 的 B/L Date 落在哪個會計月份(`C_PM_AccountingPeriod`,分工總表 §2.10),就算哪個月。
- 出口公司:PBSC 的出口公司代碼,取 `PO_BOL.EXPORT_COMPANY`,例如 NBCP-E、DJCP-E、TJZYJ-E。退稅單、批次、參數、關帳都直接存這個代碼。畫面上的 Company 顯示 AP 的公司名稱:`NBZH ( CAP-NB )` 對 NBCP-E、`TJZHJ ( CAP-TJ )` 對 DJCP-E、`TJZYJ ( CAP-TJZYJ )` 對 TJZYJ-E(§2.8)。
- 出口起算付款日(Excel Z 欄):大胖子表特有的日期,算法與 C 包共用,規格在分工總表 §2.11。
- 轉艙(倉庫出口):工廠發票的工廠是倉庫(`VENDOR.BelongsToLoc` 有值,例如 TJDC)的訂單。這種 BOL 的應退稅額改用原進倉工廠的金額算(§2.4)。
- 角色:PBSC 的 `WebRole`(使用者 → `WebUserRole` → `WebRole`)。本包用兩個:`Tax Refund User`(一般使用,只用在選單權限)、`Tax Refund Manager`(關帳、作廢批次、取消補款,後端會檢查)。兩個角色由 Steve 在 DEV 與正式站建立並指派人員。`Tax Refund User` 在退稅匯入時能代為補上工廠的 `VENDOR.CompanyTaxId`(T6),不經 Vendor IV 的 EDIT 權限(Vendor IV 有 EDIT 的是 BU Manager、System Manager);只補空白、寫 `CAPLogs`(§2.2 末段)。

### 2.2 資料表

九張表都建在 CAPBARBELL。共通欄位 `UID`(PK)、`CreatedBy`、`CreatedOn`、`ModifiedBy`、`ModifiedOn` 照分工總表 §2.2,下面不再列。金額一律 `decimal(18,2)`,日期一律 `date`。`BOL_NO`、`ExportCompany`、`INV_NO` 三種欄位的型別與長度,建表時照 PBSC 來源欄位(`PO_BOL.BOL_NO`、`PO_BOL.EXPORT_COMPANY`、`PO_INVOICE_HEADER.INV_NO`)的定義,下表寫「同來源」。跨表關聯只做邏輯關聯,不加實體 FK,也不改 PBSC 既有表的結構。

`C_PM_TaxRefund`(退稅單,一張 BOL 一張):

| 欄位 | 型別 | 說明 |
|---|---|---|
| BOL_NO | 同來源 | `PO_BOL.BOL_NO` |
| ExportCompany | 同來源 | 建單當下的 `PO_BOL.EXPORT_COMPANY` |
| Currency | varchar(30) | 納入發票的幣別,照 §2.4 判斷後存進來,不寫死(目前三家出口公司都是 `RMB`)。一張退稅單只有一種幣別:同一張 BOL 的納入發票有兩種以上幣別時不建單(T2)。這張單的金額欄(工廠貨款、應退、申報、實際、差異、補款)都是這個幣別。長度的依據見表下的說明 |
| FactoryAmount | decimal | 納入發票金額加總(快照),等於各工廠層加總 |
| TaxRate | decimal(9,4) NULL | 退稅率,Excel R 欄。納入的品項退稅率都相同時存那個值(例如 0.1300),不同時存 NULL、畫面顯示「多種」;取不到退稅率時也是 NULL,這時應退稅額也是 NULL,畫面不顯示「多種」(§2.4) |
| TaxDivisor | decimal(9,4) NULL | 分母 = 1 + 增值稅率,例如 1.1300;取不到增值稅率時是 NULL(§2.4) |
| RefundAmountExpected | decimal NULL | 應退稅額,Excel S 欄,等於各工廠層加總;算不出來時是 NULL(§2.4) |
| PaymentTermDays | int NULL | 出口起算付款日最晚那張發票的付款天數(PBSC 的付款天數,分工總表 §2.11) |
| PaymentDueDate | date NULL | 出口起算付款日,各張發票中最晚的一天 |
| ExpectedRefundDate | date NULL | 預計退稅日,Excel T 欄;各工廠層中最晚的一天 |
| DeclaredRefundAmount | decimal NULL | 申報退稅額 = 已入帳工廠的申報退稅額加總;沒有工廠入帳時是 NULL |
| ActualRefundAmount | decimal NULL | 實際退稅額 = 已入帳工廠的實際退稅額加總(各工廠已含分到的補款)+ 掛在 BOL 的有效補款(`C_PM_TaxRefund_Supplement` 中 `VENDOR_NO IS NULL`、`Status = 1` 的 `Amount`,沒有就當 0);沒有工廠入帳時是 NULL |
| DifferenceAmount | decimal NULL | 差異 = 實際退稅額 − 已入帳工廠的應退稅額加總;任一家已入帳工廠的應退稅額是 NULL 時差異也是 NULL(§2.4);沒有工廠入帳時是 NULL |
| Status | int | 見 §2.3 |
| Remark | nvarchar(500) NULL | 備註,承接 Excel X 欄的文字 |
| LastRollbackBy / LastRollbackOn / LastRollbackReason | varchar(50) / datetime / nvarchar(500) | 最近一次撤回的人、時間、原因 |

索引:`BOL_NO` 唯一,篩選條件 `Status <> 0`(一張 BOL 只能有一張沒作廢的退稅單);`(ExportCompany, Status)`。退稅單不存補款合計與最近補款日:這兩個值查詢時從 `C_PM_TaxRefund_Supplement` 加總、取最大值(見下面那張表的說明)。

- `Currency` 的長度取 varchar(30):照 §2.4 判出來的幣別取自 `PO_INVOICE_HEADER.FOREIGN_CURRENCY` 或 `PO_INVOICE_HEADER.Ref_Currency`,前者是 varchar(30)、後者是 varchar(5),取較長的那一個,存進來才不會被截斷。`C_PM_TaxRefund_Param.Currency`(底色參數的幣別)用同一個長度〔查證 2026-11-24:正式站這兩個欄位的定義;結果檔 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\run-sql\20261124_163838_taxrefund-currency-collen.txt`〕。
- 申報批次、申報日、實際退稅日、出口日期只存在工廠層(下一張表),退稅單沒有這幾欄;畫面要的「最後申報年月/批次/日、最後實際退稅日、共 N 批」查詢時從工廠層取 MAX、COUNT DISTINCT。`DeclaredRefundAmount`、`ActualRefundAmount`、`DifferenceAmount` 是工廠層的彙總,留在退稅單給查詢頁與 C 直接讀;入帳(T7)、作廢批次(T9)、新增與取消補款(T10)時,在同一個交易內從工廠層與補款表重新加總。
- `LastRollbackBy`、`LastRollbackOn`、`LastRollbackReason` 記在退稅單,不記在工廠層。

`C_PM_TaxRefund_Factory`(退稅單的工廠層,一張退稅單 × 一家工廠一列;表名、欄名、狀態碼是建議值,由負責人決定):

| 欄位 | 型別 | 說明 |
|---|---|---|
| TaxRefundUID | uniqueidentifier | 所屬退稅單 |
| VENDOR_NO | 同來源 | 工廠,`PO_INVOICE_HEADER.VENDOR_NO`。轉艙列算在原進倉工廠(原進倉工廠發票的 `VENDOR_NO`)〔推導:申報表的增值稅發票是原進倉工廠開的〕 |
| FactoryAmount | decimal | 這家工廠納入發票金額加總 |
| TaxRate | decimal(9,4) NULL | 規則同退稅單:名下納入品項只有一種退稅率時存那個值,否則 NULL |
| RefundAmountExpected | decimal NULL | 這家工廠的應退稅額 = 名下納入發票 `RefundAmount` 加總;任一張是 NULL 就是 NULL |
| PaymentTermDays / PaymentDueDate | int NULL / date NULL | 名下發票取出口起算付款日最晚的那一張 |
| ExpectedRefundDate | date NULL | 這家工廠的預計退稅日 = `PaymentDueDate` + 90;延遲底色逐家工廠判斷要用(§2.9) |
| BatchUID | uniqueidentifier NULL | 入帳的批次;NULL 就是還沒入帳 |
| DeclarationDate | date NULL | 申報日,Excel U 欄 |
| DeclaredRefundAmount | decimal NULL | 這家工廠名下申報明細「可退税额」加總 |
| ActualRefundDate | date NULL | 實際退稅日,Excel V 欄。入帳時帶批次的入帳日;之後 `Tax Refund Manager` 可以逐家工廠修改(T12),同一批的工廠可以不同。有補款也不變 |
| ActualRefundAmount | decimal NULL | 名下明細實際退稅金額加總 + 分到這家工廠的有效補款 |
| DifferenceAmount | decimal NULL | `ActualRefundAmount` − `RefundAmountExpected`;還沒入帳是 NULL,應退稅額是 NULL 時也是 NULL |
| ExportDate | date NULL | 報關出口日期,入帳時取對到明細中最早的「出口日期」;只供查詢,歸月用會計月份(§2.1) |
| Status | int | 1 有效、−1 目前沒有納入的發票(`TaxRefundFactoryStatusEnum`,建議值)。−1 的工廠應退稅額當 0,退稅單的狀態只看 `Status = 1` 的工廠(§2.3);上傳申報表時當成「工廠不在這張 BOL」(§2.3 代碼 10) |

索引:`(TaxRefundUID, VENDOR_NO)` 唯一;`BatchUID`。

- 不存工廠名稱、稅籍號碼:要用時以 `VENDOR_NO` 串 `VENDOR` 取(能從別的資料取得的就不多存,同發票快照的做法)。
- 發票快照 `C_PM_TaxRefund_Invoice` 不加工廠欄:用 `INV_NO` 串 `PO_INVOICE_HEADER.VENDOR_NO` 就能歸到工廠層。

`C_PM_TaxRefund_Invoice`(退稅單納入的工廠發票快照,一張發票一列):

| 欄位 | 型別 | 說明 |
|---|---|---|
| TaxRefundUID | uniqueidentifier | |
| INV_NO | 同來源 | 工廠發票的發票號,`PO_INVOICE_HEADER.INV_NO`。`SourceType 0` 存這張 BOL 的工廠發票;`SourceType 1` 存原進倉工廠發票的發票號(§2.4)。工廠、發票日、原進倉 CAP# 都用它串回去取,不另存(見表下的說明) |
| SourceType | int | 0 這張 BOL 的工廠發票、1 轉艙(原進倉工廠的發票,§2.4) |
| InvoiceAmount | decimal | 建單或重算當下的發票金額(算法見 §2.4;轉艙是這張 BOL 出貨的部分) |
| TaxRate | decimal(9,4) NULL | 這張發票的退稅率;品項退稅率不同,或有品項取不到退稅率時是 NULL |
| RefundAmount | decimal NULL | 這張發票的應退稅額;算不出來時是 NULL(§2.4) |
| PaymentTermDays | int NULL | 這張發票適用的付款天數(分工總表 §2.11);查不到是 NULL |
| PaymentDueDate | date NULL | 這張發票的出口起算付款日,Excel Z 欄 |
| Status | int | 1 納入、−1 目前不符合 §2.4 的納入條件(`TaxRefundInvoiceStatusEnum`:`Included = 1`、`Excluded = −1`)。由建單與重算依當下的條件判斷,使用者不能手動改 |

索引:`(TaxRefundUID, INV_NO)` 唯一;`INV_NO`。

- 這張表不存工廠、工廠名稱與發票日:要用時一律以 `INV_NO` 串 `PO_INVOICE_HEADER` 即時取 `VENDOR_NO`、`VENDOR_NAME`、`INVOICE_DATE`。`INV_NO` 是 `PO_INVOICE_HEADER` 的主鍵,而且主鍵只有這一欄,所以一列快照只會串到一張發票〔查證 2026-11-24:正式站 `sys.indexes`,`PK_PO_INVOICE_HEADER` 的鍵欄只有 `INV_NO`;結果檔 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\run-sql\20261124_155741_taxrefund-invoice-currency-invno.txt`〕。
- 這張表也不存原進倉 CAP#:轉艙列(`SourceType 1`)的 `INV_NO` 是原進倉工廠發票的發票號,用它串到 `PO_INVOICE_HEADER` 後,再以那張發票的 `BOL_NO` 串 `PO_BOL` 取 `EXPORT_REFERENCE`,就是原進倉 CAP#;原進倉工廠同樣取那張發票的 `VENDOR_NO`。

`C_PM_TaxRefund_Batch`(申報批次):

| 欄位 | 型別 | 說明 |
|---|---|---|
| ExportCompany | 同來源 | 上傳時選的出口公司 |
| DeclareYearMonth | varchar(6) | 申報年月,`202609` |
| BatchSeq | varchar(3) | 申報批次,`001` |
| DeclFormat | varchar(10) | 上傳時採用的申報表格式:`NB` 寧波稅務局、`TJ` 天津稅務局(§2.5) |
| TaxpayerName | nvarchar(100) NULL | 申報表表頭的纳税人名称;寧波格式才有,天津格式沒有、存 NULL |
| SourceFileNames | nvarchar(1000) | 上傳的檔名,以分號分隔;檔案本身在確認入帳時存成附件,掛在這個批次底下(T7) |
| DeclarationDate | date | 申報日,使用者填;不能晚於今天(T7) |
| DeclaredAmount | decimal | 明細可退税额加總;寧波格式另外跟表頭「申报退税额」核對 |
| ExpectedAmount | decimal | 這批對到的工廠(工廠層)應退稅額加總,NULL 的不計 |
| ReceivedDate | date | 入帳日,使用者填;不能晚於今天、不能早於申報日(T7)。之後不跟著工廠的實際退稅日改(T12) |
| ReceivedAmount | decimal | 實際退稅金額,等於明細各列實際退稅金額加總;T12 改了明細金額後重新加總 |
| Status | int | 見 §2.3 |
| Remark | nvarchar(500) NULL | |

索引:`(ExportCompany, DeclareYearMonth, BatchSeq)` 唯一,篩選條件 `Status <> -1`。

`C_PM_TaxRefund_BatchLine`(申報明細,一列進貨明細一列):

| 欄位 | 型別 | 說明 |
|---|---|---|
| BatchUID | uniqueidentifier | |
| RefNo | varchar(17) | 关联号 |
| SeqNo | varchar(8) | 进货明细的序号 |
| PurchaseInvoiceNo | varchar(30) | 进货凭证号 |
| SupplierTaxNo | varchar(30) | 進貨明細「供货方纳税号」(天津)/「供货方纳税人识别号」(寧波)的原值。統一社會信用代碼 18 碼,長度取 30 留餘裕 |
| InvoiceDate | date NULL | 开票日期 |
| ProductName | nvarchar(100) | 商品名称 |
| TaxableAmount | decimal | 计税金额 |
| RefundRatePct | decimal(9,4) | 退税率(%),檔案原值,例如 13.0000 |
| RefundableAmount | decimal | 可退税额 |
| ExportInvoiceNo | varchar(30) NULL | 出口明細的出口发票号 |
| CustomsDeclarationNo | varchar(21) NULL | 出口货物报关单号 21 碼 |
| CustomsDeclarationNo18 | varchar(18) NULL | 前 18 碼 |
| ExportDate | date NULL | 出口日期 |
| FobUSD | decimal NULL | 美元离岸价 |
| ActualRefundAmount | decimal | 實際退稅金額,預設等於可退税额,使用者可改 |
| BOL_NO | 同來源 | 歸屬的 BOL |
| VENDOR_NO | 同來源 | 入帳當下對到的工廠。和 `SupplierTaxNo` 一起記下當時怎麼對的,之後廠商主檔改了也查得到 |
| MatchMethod | int | 0 依報關單號自動對到、1 使用者輸入 CAP#、2 一張報關單對到兩個 CAP# 時使用者用下拉選的 CAP#(2 是建議值,由負責人決定) |

索引:`BatchUID`、`(BOL_NO, VENDOR_NO)`、`CustomsDeclarationNo18`。

`C_PM_TaxRefund_Supplement`(補款,掛在退稅單底下;一次補款依分配寫成幾列,共用補款編號;T10):

| 欄位 | 型別 | 說明 |
|---|---|---|
| TaxRefundUID | uniqueidentifier | 所屬退稅單(`C_PM_TaxRefund.UID`) |
| SupplementNo | int | 補款編號,同一張退稅單內流水(1、2、3…);同一次補款的各列共用,取消時整個編號一起取消 |
| VENDOR_NO | 同來源 NULL | 分到的工廠;NULL 是掛在 BOL(超過各工廠差額合計的部分) |
| ReceivedDate | date | 補款日,使用者填;要晚於分到的工廠的入帳日(掛在 BOL 的列比 BOL 最後實際退稅日)、不能晚於今天 |
| Amount | decimal | 這一列分到的金額,要大於 0(0 元的分配不寫入);同一個補款編號各列加總就是這次的補款金額,補款金額不設上限 |
| Remark | nvarchar(500) | 說明,必填(例如稅局補件的文號或原因) |
| Status | int | 1 有效、0 取消 |
| CancelReason | nvarchar(500) NULL | 取消原因;取消時必填 |

索引:`(TaxRefundUID, SupplementNo)`。`ReceivedDate`、`Remark`、`Status`、`CancelReason` 在同一個補款編號的各列都相同(每列都存)。登錄者是 `CreatedBy`;補款列新增後不能修改,只能取消,所以取消的人與時間就是 `ModifiedBy`、`ModifiedOn`。

- 這張表不存 BOL 與出口公司:要用時一律以 `TaxRefundUID` 串回 `C_PM_TaxRefund` 取 `BOL_NO`、`ExportCompany`(凍結檢查用的出口公司也是這樣取)。
- 補款合計 = 這張退稅單 `Status = 1` 的 `Amount` 加總(一家工廠的補款合計再加 `VENDOR_NO` 條件);最近補款日 = `Status = 1` 的 `ReceivedDate` 最大值。兩個都不存欄位,畫面與 API 要用時查詢當下算;沒有有效補款時,補款合計當 0、最近補款日是 NULL。

`C_PM_TaxRefund_Param`(底色參數,一家出口公司的一種幣別各有自己的參數):`ExportCompany`、`Currency` varchar(30)(這一筆參數管哪一種幣別的退稅單;寫法跟退稅單的 `Currency` 相同,例如 `RMB`)、`EffectiveFrom` date、`DiffTolerance` decimal(18,2)(差異容許值,單位就是這一列的 `Currency`)、`DelayDays` int(超過預計退稅日幾天算延遲)、`Status` int(1 有效、0 停用)。唯一索引 `IX_U_C_PM_TaxRefund_Param_Company_Cur_From`:`(ExportCompany, Currency, EffectiveFrom)`,篩選條件 `Status = 1`。畫面底色依退稅單的出口公司與幣別,取今天生效的那一筆(`EffectiveFrom` ≤ 今天的最新一筆),容許值與延遲天數都用這一筆;查不到就不上底色,並提示「尚未設定退稅參數」(§2.9)。退稅率不放這張表(§2.4)。

`C_PM_TaxRefund_DeclFormat`(申報表格式對照,記每家出口公司用哪一種申報表格式):`ExportCompany`、`DeclFormat` varchar(10)、`EffectiveFrom` date、`Status` int(1 有效、0 停用)、`Remark` nvarchar(500) NULL。索引 `(ExportCompany, EffectiveFrom)` 唯一,篩選條件 `Status = 1`。上傳申報表時,取這家出口公司今天生效的那一筆(`EffectiveFrom` ≤ 今天的最新一筆)。格式代碼由程式定義:`NB` 寧波稅務局、`TJ` 天津稅務局(兩種格式的差別見 §2.5)。每種格式的申報表金額是什麼幣別也由程式定義,不存在這張表:`NB`、`TJ` 都是 `RMB`(§2.5)。初值:NBCP-E 用 `NB`;TJZYJ-E、DJCP-E 用 `TJ`。

`C_PM_Close`(退稅關帳):`ExportCompany`、`ClosingDate` date。一家出口公司每次關帳新增一列,最新的關帳日就是這家出口公司最大的 `ClosingDate`。這張表沒有狀態欄:本包不做反關帳(§7),關帳列只會新增,不改也不停用。

範例資料(示意值,除了標明「實際值」的以外):

| 表 | 內容 |
|---|---|
| `C_PM_TaxRefund` | BOL 3317484280705、NBCP-E、Currency RMB、FactoryAmount 21,445.67、TaxRate 0.1300、TaxDivisor 1.1300、RefundAmountExpected 2,467.20、PaymentTermDays 28、PaymentDueDate 2024-01-30、ExpectedRefundDate 2024-04-29、Status 100 |
| `C_PM_TaxRefund_Invoice` | 三列,都是 SourceType 0:INV_NO 1000001 14,100.00 → 1,622.12;1000002 5,000.00 → 575.22;1000003 2,345.67 → 269.86。每一列的工廠與發票日不在這張表,用 INV_NO 串 `PO_INVOICE_HEADER` 取 |
| `C_PM_TaxRefund_Batch` | NBCP-E、DeclareYearMonth 202609、BatchSeq 001、DeclFormat NB、DeclarationDate 2026-10-23、DeclaredAmount 5,412,856.22、ReceivedDate 2026-10-27、ReceivedAmount 5,412,856.22(申報年月、批次、金額、日期是 Ellyn 檔案的實際值;檔案的纳税人是宁波镇华,就是 NBCP-E〔查證:`D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\建立_SGMV基礎資料_AEP.sql` 的 Party 名稱〕) |
| `C_PM_TaxRefund_Factory` | 示意:HCH38-061 那張退稅單四列,工廠 HBDW、HBTX、HBDS、HBYK,`Status` 都是 1;HBDW、HBTX 的 `BatchUID` 是批次 202609-001、有申報日、實際退稅日與金額;HBDS、HBYK 的 `BatchUID` 是 NULL → 這張退稅單是部分已退(§2.3) |
| `C_PM_TaxRefund_BatchLine` | 关联号 20260900100000001、进货凭证号 26322000002137028971、计税金额 12,477.88、可退税额 1,622.12、报关单号 223120260001002339001(這幾個值是 Ellyn 檔案的實際值);ActualRefundAmount 1,622.12、SupplierTaxNo、BOL_NO、VENDOR_NO、MatchMethod 是示意 |
| `C_PM_TaxRefund_Supplement` | 兩列,同一次補款(示意):TaxRefundUID 都是 BOL 3317484280705 那張退稅單的 UID、SupplementNo 都是 1、ReceivedDate 都是 2026-11-10、Remark 都是「稅局補件後補退」、Status 都是 1;第一列 VENDOR_NO 是一家已入帳的工廠、Amount 0.50,第二列 VENDOR_NO NULL(掛在 BOL)、Amount 0.15 |
| `C_PM_TaxRefund_Param` | 三列(初值):NBCP-E、DJCP-E、TJZYJ-E 各一筆,Currency 都是 RMB、DelayDays 0、Status 1;DiffTolerance 7 與 EffectiveFrom 是示意(容許值的初值怎麼定見 §2.8 #21)。日後 NBCP-E 出現 `USD` 的退稅單時,再加一列 NBCP-E、Currency USD,它的 DiffTolerance 單位是美元 |
| `C_PM_TaxRefund_DeclFormat` | 三列(初值):NBCP-E `NB`、TJZYJ-E `TJ`、DJCP-E `TJ`,Status 都是 1;EffectiveFrom 是示意,填一個不晚於今天的日期 |

PBSC 既有表的寫入(不改結構,只有 T6 代為補稅籍號碼時寫):

- `VENDOR.CompanyTaxId`:退稅匯入時代為補上空白的稅籍號碼(T6)。欄位在 `D:\Source Code\WEB\ProductionPBSC\App_Code\Model\Vendor\Entity\VendorEntity.cs` 第 69 行;`D:\Source Code\~SQL\~Table\Table VENDOR.sql` 沒有這一欄〔查證〕,型別與長度在 DEV 查(T1 第 4 點第 1 步)。
- `CAPLogs`:每次代為補上寫一筆,`LogType = 'LOG_TYPE_FOR_Vendor_Info_EDIT'`,讓 Vendor IV 的 Edit Log 查得到。Vendor IV 的 Edit Log 依這個 LogType 歸到 VendorInfo〔查證:`D:\Source Code\WEB\ProductionPBSC\App_Code\Model\Vendor\Data\VendorMgr.cs` 第 2138 行〕;Vendor IV 存檔時由 `D:\Source Code\WEB\ProductionPBSC\Module\Vendor\Vendor4General.aspx.cs` 第 819 行用 log4net 寫,第五個參數是 `VENDOR_NO`〔查證〕。PBSC Web API 目前沒有寫 `CAPLogs` 的程式(`PBSC.CAP.WebApi` 底下 .cs 搜 `CAPLogs` 0 筆)〔查證〕,寫法與欄位由負責人決定。

### 2.3 狀態

退稅單 `Status`(`TaxRefundStatusEnum`,用間隔整數):

| 代碼 | 名稱 | 怎麼進來 | 之後可以做什麼 |
|---|---|---|---|
| 100 | Draft 草稿 | 排程每天建單(T11),或 PG 直接呼叫 `CreateByBLDate` 指定區間建單(T2);作廢批次後沒有工廠還在入帳狀態 | 重算、入帳登錄;BOL 取消時由排程作廢 |
| 300(建議值,由負責人決定) | PartiallyRefunded 部分已退 | 確認入帳後還有工廠沒入帳;或作廢批次後還有別批的工廠已入帳 | 沒入帳的工廠由排程每天重算(T2)、可以再入帳;已入帳的工廠可以補款(T10);作廢批次後依剩下的工廠回到 100 或維持 300;BOL 取消時不作廢(T2) |
| 400 | Refunded 已退稅 | 確認入帳後,`Status = 1` 的工廠全部入帳 | 新增與取消補款(不改狀態);作廢批次後依剩下的工廠回到 300 或 100,還有有效補款時要先取消補款(T9) |
| 0 | Void 作廢 | BOL 取消(`PO_BOL.EBWF_STAGE = 'Canceled'`)時,排程自動作廢這張 BOL 的草稿,備註 `BOL Canceled`(T2、T11);沒有手動作廢 | 不能再改 |

- 狀態只看工廠層 `Status = 1` 的工廠:都沒入帳是 100、部分入帳是 300、全部入帳是 400。工廠層 `Status = −1`(目前沒有納入的發票)的工廠不算。確認入帳、作廢批次、重算後都照這條重定狀態。
- 使用者收到退稅款才上傳申報表,申報與入帳在同一次登錄寫入,所以沒有「已申報、待入帳」的狀態。
- 差異不另設狀態:有沒有差異看 `DifferenceAmount`,畫面依容許值上底色(§2.9)。
- 不走上表沒列的路徑。還沒入帳的工廠都可以重算(草稿與部分已退):排程每天檢查時,工廠發票、退稅率、付款條件的異動都會反映到這些工廠的應退稅額與預計退稅日;已入帳的工廠,退稅率、應退稅額、出口起算付款日、預計退稅日都不能改;建單時資料不全而存 NULL 的欄位(§2.4),那家工廠入帳以後也不補。
- 改備註任何狀態都可以(作廢除外)。

申報批次 `Status`(`TaxRefundBatchStatusEnum`):1 有效、−1 作廢。上傳確認時直接建成 1。

申報明細的對應結果(`TaxRefundLineMatchStatusEnum`):只用在預覽與檢查 CAP# 的回應,不存進資料庫;確認入帳時每一列都必須是 0。

代碼 2、8～11 是建議值,由負責人決定;5 不使用。

| 代碼 | 意思 | 畫面(T6) |
|---|---|---|
| 0 | 已對應到 BOL × 工廠(這張 BOL 還沒有退稅單時,確認入帳會照 T2 的規則補建) | — |
| 1 | 報關單號在 PBSC 查不到 | CAP# 輸入框 |
| 2 | 報關單號對到兩張 BOL,而且兩張都有這家工廠 | CAP# 下拉逐列選;這家工廠已入帳的 CAP# 列出但不能選。兩張都已入帳是代碼 11 |
| 3 | BOL 在 `PO_BOL` 找不到 | CAP# 輸入框 |
| 4 | BOL 屬於別的出口公司 | CAP# 輸入框 |
| 6 | 還沒有退稅單,而且照 T2 的規則補建不了(原因同 T2 的略過原因) | CAP# 輸入框 |
| 7 | 退稅單幣別與申報表不同:這張 BOL 的退稅單 `Currency` 不等於申報表格式對應的幣別(§2.5)。還沒有退稅單、確認入帳時要補建的,用補建會得到的幣別比 | CAP# 輸入框 |
| 8 | 稅籍號碼找不到廠商 | 工廠下拉,只列這張 BOL 上還沒設定稅籍號碼的工廠 |
| 9 | 稅籍號碼對到多家廠商(先限縮成這張 BOL 上的工廠後仍有多家) | 擋 |
| 10 | 工廠不在這張 BOL(含工廠層 `Status = −1`、目前沒有納入發票的工廠) | 擋 |
| 11 | 這家工廠已入帳 | 擋 |

- 判斷順序:先定 CAP# 候選(依報關單號自動帶出,或使用者輸入)→ 稅籍號碼對工廠(對到多家時只看候選 BOL 上的工廠)→ 工廠在不在這張 BOL → 兩張 BOL 都有這家工廠時要選 CAP# → 這家工廠已入帳。3、4、6、7 在 CAP# 對到一張 BOL 後檢查(T6 第 4 點第 8 步)。
- 1、3、4、6、7 要輸入 CAP#,2 要選 CAP#,8 要選工廠;9、10、11 擋下,不能確認。輸入或選擇的值也要通過同一套檢查(T6)。

### 2.4 計算規則

- 納入的工廠發票(前四個條件與發票匯入程式把工廠發票匯進 AP 時用的相同,出處在 `D:\Source Code\AEP\InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Data\PBSCContext.cs`〔查證〕):
  - `PO_INVOICE_HEADER.TYPE = 'FACTORY'`(第 235 行)。
  - `ISNULL(PO_INVOICE_HEADER.STATUS, '') = 'Closed'`(第 236 行)。
  - 發票的 `BOL_NO` 在 `PO_BOL` 找得到,且 `PO_BOL.EBWF_STAGE IN ('Importing', 'Receiving', 'AP Review', 'Complete')`(第 266 行)。
  - 算出的發票金額大於 0。
  - 不是免費樣品訂單:`ISNULL(PO_HEADER.FREE_SAMPLE, 0) = 0`,`PO_HEADER` 以 `PO_HEADER.PO_NO = PO_BOL.BOOKING_NO` 串接。照現行文中退稅 SP 的條件〔查證〕(`D:\Source Code\~SQL\Procedure\WenData\CAP_GET_WEN_DATA_BY_EXPORT_TAX_RETURN.sql` 第 89、101 行)。
  - 工廠不是倉庫:`VENDOR.BelongsToLoc` 沒有值。倉庫那張發票不算,改用下面「轉艙」的金額。
  - 不是進倉 BOL:`ISNULL(PO_BOL.SHIP_TO_COUNTRY, '') <> 'CHINA'`。進倉 BOL 不建退稅單。`PO_BOL.SHIP_TO_COUNTRY varchar(30)` 存在〔查證:`D:\Source Code\~SQL\~Table\TABLE PO_BOL.sql` 第 44 行〕;進倉 BOL 的值寫成 `CHINA` 是 Steve 的說法,沒有另查資料分布。
- 發票金額:逐明細列(`PO_INVOICE_DETAIL`)算「數量 × 換算後單價」,四捨五入到小數 2 位,再加總。
  - 換算後單價 = `CAST(PO_INVOICE_DETAIL.UNIT_AMT * PO_INVOICE_HEADER.Ref_Exchange_Rate AS DECIMAL(16,8))`〔查證〕(`PBSCContext.cs` 的 `GetInvoiceDetail`,第 336 行)。
  - 每列 = `Math.Round(QUANTITY × 換算後單價, 2, MidpointRounding.AwayFromZero)`〔查證〕(`D:\Source Code\AEP\InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Model\InvoiceAgent\FactoryInvoiceAgent.cs` 第 289 行)。
  - 略過 `DESCRIPTION = 'PDER'` 的列與數量小於等於 0 的列〔查證〕(`FactoryInvoiceAgent.cs` 第 273 行)。
  - 匯進 AP 時還會略過「商品在 AP 找不到對應 Item」的列(`FactoryInvoiceAgent.cs` 第 275-276 行)。PBSC 這邊沒有 AP 的 Item,這個條件不套用。
- 幣別:每張工廠發票的幣別,`Ref_Exchange_Rate` 不等於 1 時是 `PO_INVOICE_HEADER.Ref_Currency`,等於 1 時是 `ISNULL(FOREIGN_CURRENCY, 'USD')`〔查證〕(`FactoryInvoiceAgent.cs` 第 205-214 行、`PBSCContext.cs` 第 307 行)。退稅單依納入發票的幣別建單,`C_PM_TaxRefund.Currency` 存判出來的那個幣別,程式不寫死人民幣。同一張 BOL 的納入發票(含轉艙換進來的原進倉工廠發票)有兩種以上幣別時不建單,略過原因「發票幣別不一致」(T2)。不同幣別不換算。
  - 〔查證 2026-11-24,正式站〕三家出口公司(NBCP-E、DJCP-E、TJZYJ-E)B/L Date 在 2024-11-01 以後的 BOL 底下的工廠發票共 34,584 張(NBCP-E 24,373、DJCP-E 8,086、TJZYJ-E 2,125),狀態全部是 `Closed`。`Ref_Exchange_Rate` 全部等於 1、`FOREIGN_CURRENCY` 全部是 `RMB`,照上面的規則全部判成人民幣,寫法只有 `RMB` 一種。腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\PBSCC-6714_查證_工廠發票幣別分布_正式站.sql`,結果檔 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\PBSCC-6714_查證_工廠發票幣別分布_正式站_結果.txt`。
  - 不能只看 `Ref_Currency`:同一批 34,584 張裡,`Ref_Currency` 有 34,055 張是 `USD`、只有 529 張是 `RMB`。匯率等於 1 時這一欄不採用;只看它會把絕大多數人民幣發票當成美元。
- 退稅率:逐品項取,取法與工作包 D 算合同金額(G)相同,規格在 `D:\Claude Cowork\BQL\Payment Mgmt\docs\PBSCC-6709\PBSCC-6709_工作包D-SGMV作為PayBy.md` §2.2 表格的「退稅率」那一列:先找品項的 `TaxRate`,沒有再找品類的 `TaxRate`,都沒有用 `SystemParameter` 的 `Default4ERAD`;`TaxRate` 依 B/L Date 取生效的那一筆,同一天有兩筆生效時取 `StartDate` 最晚的一筆;`Default4ERAD` 取執行當天的值。品項是 `PO_INVOICE_DETAIL.DESCRIPTION`。
- 分母 = 1 + 增值稅率,增值稅率照同一張表「VAT」那一列取(`SystemParameter` 的 `Default4VAT`;日期用 `OrgBolDate`,年份大於 1900 才用,否則用 B/L Date)。
- `Default4VAT`、`Default4ERAD` 的換算照合同的 SP `CAP_GET_INVOICE_EXPORT_TOTAL_TOOL`:參數值先取到小數 2 位,除以 100 後再取到小數 2 位。查不到值時當成沒有值(NULL),不當 0。
- 每張發票的應退稅額:發票明細依退稅率分組,每組 ROUND(該組金額 ÷ 分母 × 退稅率, 2),再加總。全部品項同一個退稅率時,就是 ROUND(InvoiceAmount ÷ TaxDivisor × TaxRate, 2)。每家工廠的應退稅額 = 名下發票加總;退稅單的應退稅額 = 各工廠加總(工廠層 `Status = −1` 的當 0)。先逐張四捨五入再加總,跟 Excel S 欄逐列算法一樣。
- 轉艙:BOL 上倉庫那張工廠發票不算;改取原進倉工廠的金額,算法跟上面「發票金額」那一條相同,只是數量換成這張 BOL 的出貨數量。
  - 換算後單價 = `CAST(原進倉工廠發票明細的 UNIT_AMT * 原進倉工廠發票的 Ref_Exchange_Rate AS DECIMAL(16,8))`。匯率用原進倉工廠發票自己的 `PO_INVOICE_HEADER.Ref_Exchange_Rate`,不是出口 BOL 上倉庫那張發票的。
  - 每列 = `Math.Round(這張 BOL 的出貨數量 × 換算後單價, 2, MidpointRounding.AwayFromZero)`;逐列四捨五入到小數 2 位後,依原進倉工廠發票加總,分列存進快照(`SourceType 1`,`INV_NO` 存原進倉工廠發票的發票號)。
  - 原進倉工廠與原進倉 CAP# 不另存,用 `INV_NO` 串 `PO_INVOICE_HEADER` 取:原進倉工廠是那張發票的 `VENDOR_NO`;原進倉 CAP# 是以那張發票的 `BOL_NO` 串 `PO_BOL` 取到的 `EXPORT_REFERENCE`(§2.2)。幣別照原進倉工廠發票判斷,判法同上面「幣別」那一條。
  - 連結方式已在正式站查證(待確認 CheckList 第 25 項):`D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\查證_轉艙列取法_集合式查詢_正式站.sql` 的步驟 1～4,2026 年 DJCP 的 40 列轉艙列金額與 Excel 全部相同。這支查證腳本用的是原始單價(`PO_INVOICE_DETAIL.UNIT_AMT`),沒有乘匯率:正式站目前工廠發票的 `Ref_Exchange_Rate` 全部是 1,乘不乘匯率算出來的金額相同〔推導:依據是上面「幣別」那一條的查證,範圍是三家出口公司 B/L Date 在 2024-11-01 以後的 BOL 底下的工廠發票;那次沒有另外挑出原進倉工廠發票來看〕。
  - 退稅率照原進倉的品項取,依的是這張出口 BOL 的 B/L Date。
- 四捨五入一律用 `Math.Round(x, 2, MidpointRounding.AwayFromZero)`,跟 Excel 的 ROUND 一致。
- 每張發票的出口起算付款日與付款天數:呼叫與 C 包共用的計算類別(`PBSC.CAP.WebApi\Services\CoverSheetII\ExportPaymentDateService`),規格只寫在分工總表 §2.11,本文不重寫。每家工廠取名下發票中最晚的一天,退稅單取各張中最晚的一天,`PaymentTermDays` 存那一張的天數。
- 預計退稅日 = 出口起算付款日 + 90 天:每家工廠用自己的出口起算付款日算;退稅單取各工廠最晚的一天。
- 資料不全時照樣建單,算不出來的欄位存 NULL,不用 0 或預設值帶過:
  - 任一張納入發票查不到付款條件(共用類別回 NULL)→ 退稅單的出口起算付款日、預計退稅日是 NULL。
  - 取不到增值稅率(`Default4VAT` 在該日期查不到值)→ `TaxDivisor` 是 NULL,每張發票與退稅單的應退稅額都是 NULL。
  - 任一個品項取不到退稅率(品項、品類的 `TaxRate` 與 `Default4ERAD` 都沒有值)→ 那張發票的 `TaxRate` 與應退稅額是 NULL,退稅單的 `TaxRate` 與應退稅額也是 NULL;不拿其他發票的小計當成整張單的應退稅額。
  - 提醒使用者的地方有兩處:BOL 清單把算不出來的那幾格以警示色顯示(§2.9 第 4 條);上傳申報表預覽時列出算不出應退稅額的 BOL 與原因(T6)。兩處都只提醒,不擋入帳。
  - 還沒入帳的工廠重算時,資料補齊了就補上值。已入帳的工廠不補:應退稅額是 NULL 的工廠,入帳後 `DifferenceAmount` 也是 NULL。
  - 加總(批次的 `ExpectedAmount`、查詢頁的應退與差異合計)時,NULL 的不計。
- 退稅率與分母在建單與重算時取,存進快照、工廠層與退稅單;之後來源再改,不影響已入帳的工廠。

計算範例(示意值,B/L Date 2023-12-30 是週六、TaxRate 0.13、TaxDivisor 1.13):

| 發票金額 | 付款天數 | 應退稅額 | 出口起算付款日 |
|---|---|---|---|
| 14,100.00 | 28 | 1,622.12 | 2024-01-30 |
| 5,000.00 | 21 | 575.22 | 2024-01-23 |
| 2,345.67 | 28 | 269.86 | 2024-01-30 |
| 合計 21,445.67 | 存 28 | 2,467.20 | 取最晚 2024-01-30,預計退稅日 2024-04-29 |

〔推導〕14,100.00 這張算出的 1,622.12,正好等於 Ellyn 申報表第一列的可退税额(计税金额 12,477.88 × 13%);工廠發票是含稅金額時,系統的應退稅額與申報表一致。含稅與否從程式看不出來。

### 2.5 申報表的格式(依出口公司)與對回 BOL 的路徑

各地稅務局系統下載的申報表版面不同。一家出口公司用哪一種格式,由 `C_PM_TaxRefund_DeclFormat` 今天生效的那一筆決定(§2.2);每種格式一個讀檔類別(T6),讀出來的結構相同,之後帶出 CAP#、預覽、確認入帳都不分格式。目前有兩種:寧波稅務局(`NB`)、天津稅務局(`TJ`)。兩種都是同一批次兩張表(進貨明細、出口明細),靠关联号對應。

申報表的幣別:寧波、天津兩種申報表的金額(计税金额、可退税额、退税额、申报退税额)都是人民幣。每種格式對應的幣別由程式定義,寫在該格式的讀檔類別(T6):`NB`、`TJ` 都是 `RMB`。退稅單的幣別依發票(§2.4),所以對到的退稅單 `Currency` 跟申報表格式的幣別不同時不能對應(§2.3 代碼 7);確認入帳時替 BOL 補建出來的退稅單也一樣。日後多一種格式時,在新的讀檔類別定義它的幣別。

#### 寧波稅務局(NB)

〔查證〕2026-11-09 以 ExcelDataReader 3.7.0 實際讀 `D:\Claude Cowork\BQL\Payment Mgmt\From Ellyn\退稅\` 的 202609-001 兩個檔,以下是對檔案本身的事實(本包用哪個套件讀見 T6):

- 檔案是真正的 BIFF8 .xls(檔頭 `D0 CF 11 E0`),不是改副檔名的 HTML。
- 每個檔一個工作表。表頭在前 5 列:第 1 列表名(含「进货明细申报表」或「出口明细申报表」);第 2 列有「申报年月：2026年09月」「申报批次：001」;第 3 列「纳税人名称：…」;第 4 列「申报退税额：5,412,856.22」。這些字在兩個檔的欄位位置不同(進貨在第 6、12 欄,出口在第 5、11 欄,從 0 起算),要掃整列找字,不要寫死欄位。
- 第 6 列是標題列(第一格「序号」),第 7 列是欄號 1、2、3…,之後是明細。標題文字裡有換行,例如「退税率\n（%）」「出口商品\n代码」,比對前先去掉所有空白。
- 每頁重複表頭與標題列(出口明細 70 次、進貨明細 84 次),最後幾列是簽章欄與「第N页/共N页」。明細列的判斷:第 0 欄是 8 位數字、第 1 欄是 17 位數字。
- 所有值讀出來都是字串:金額帶千分位逗號(`1,802.43`)、日期是 `2026-03-14`、数量是 `999.00000`。
- 202609-001 的實際數字:進貨明細 1,163 列、不重複关联号 1,043 個,可退税额加總 5,412,856.22 = 表頭;出口明細 1,043 列,报关单号全部 21 碼,前 18 碼不重複 106 張。
- 同一批次的 `2026年出口退税明细20260901.xlsx` 的 `2026SUM` 工作表記這批的申報日期 2026-10-23、退稅時間 2026-10-27;表頭的申报年月是 2026年09月,所以**申報日要使用者填,不能從申报年月推**(兩種格式都一樣)。這個 .xlsx 不用上傳。

#### 天津稅務局(TJ)

〔查證〕2026-11-24 以 NPOI 2.0.6 實際讀 `D:\Claude Cowork\BQL\Payment Mgmt\From Rita\` 的兩個檔(`外贸企业出口退税进货明细申报表（原始档）.xls`、`外贸企业出口退税出口明细申报表（原始档）.xls`,202609 批次 001),以下是對檔案本身的事實:

- 檔案也是 BIFF8 .xls(檔頭 `D0 CF 11 E0`),每個檔一個工作表。
- 第 1 列就是欄名,第 2 列起全部是明細。沒有表名、沒有表頭那幾列,也沒有分頁重複的標題列、欄號列、簽章欄與頁尾。
- 每一列的前兩欄是「申报年月」(`202609`)、「申报批次」(`001`),第 3 欄才是「序号」(8 位數字)、第 4 欄是「关联号」(17 位數字)。所以寧波格式「第 0 欄 8 位數字、第 1 欄 17 位數字」的明細列判斷不能套用,欄位一律用欄名找。
- 沒有表頭的「申报退税额」,也沒有「纳税人名称」。
- 出口明細多一欄「退税额」(寧波格式的出口明細沒有這一欄)。這個檔裡,每個关联号的出口明細「退税额」都等於同一個关联号進貨明細「可退税额」的加總(133 個关联号全部相同)。
- 欄名與寧波格式有少數不同:進貨明細是「退税率%」「征税率%」「供货方纳税号」(寧波格式是「退税率（%）」「征税率（%）」「供货方纳税人识别号」)。兩種格式共用的欄位(例如「可退税额」「进货凭证号」「出口货物报关单号」「美元离岸价」)欄名相同;比對欄名時用開頭比對。
- 所有值讀出來都是字串:金額沒有千分位逗號(`3658.41`)、日期是 `2026-08-03`、数量是 `233`、退税率是 `13`。
- 202609 批次 001 的實際數字:進貨明細 154 列、出口明細 133 列、不重複关联号 133 個;進貨明細可退税额加總 831,911.05 = 出口明細退税额加總;出口明細的报关单号全部 21 碼,前 18 碼不重複 34 張。

#### 報關單號對回 BOL(兩種格式相同)

報關單號對回 BOL(全部在 CAPBARBELL 同一個庫):

```
出口明細.出口货物报关单号(21 碼)取前 18 碼
  → B_Customs_Declaration_Summary.CustomNO(去空白後取前 18 碼,Status <> 0)
  → 同一列的 BOLNO
  → PO_BOL.BOL_NO
  → C_PM_TaxRefund(BOL_NO,Status <> 0)
進貨明細以关联号找到對應的出口明細列,可退税额就算給那張 BOL 的那家工廠(下一段)
```

進貨明細對回工廠:

```
進貨明細.供货方纳税号(天津)/供货方纳税人识别号(寧波)
  → VENDOR.CompanyTaxId(兩邊去空白後比對)
  → VENDOR_NO
  → 對到多家廠商時,只看這張 BOL 上的工廠
```

- 一張報關單對到兩個 CAP# 時,依工廠在哪一張 BOL 自動分;兩張 BOL 都有這家工廠時由使用者選 CAP#(§2.3 代碼 2)。
- 稅籍號碼找不到廠商時,使用者選工廠、按「是」代為補上那家工廠的 `CompanyTaxId`(T6;§2.2 末段)。

- `B_Customs_Declaration_Summary` 是 PBSC 的海關預錄單主檔,`BOLNO`、`CustomNO` 由 PBSC Web API 寫入〔查證〕(`PBSC.CAP.WebApi.Repository\Repository\CustomPredeclarationRepository.cs` 第 429-430 行的 INSERT)。`Status`:0 Delete、100 Draft、200 Confirmed、300 ContractSend、310 PartiallySend〔查證〕(`PBSC.CAP.WebApi.Repository\Enums\CustomPredeclarationSummaryStatusEnum.cs`)。欄位對照的類別是 `PBSC.CAP.WebApi.Repository\Entity\B_Customs_Declaration_SummaryEntity.cs`。
- 這條路徑在 DEV 幾乎對不到東西:2026-11-09 查 DEV,這張表只有 24 筆有效資料,ETD 最晚 2025-04-10,23 筆的 `CustomNO` 等於預錄單號而不是報關單號,Ellyn 202609 的 106 張報關單號一張都對不到。所以對不到時的處理(手動指定 BOL、重新比對)是正常流程的一部分,不是例外。正式站的完整度要 Steve 決定何時抽查(見 T6 第 1 步)。
- `CustomClearance`、`CustomClearance_PO_BOL` 是美國進口清關,不是出口報關單,不要用。

### 2.6 本包不產生會計分錄

本包只做退稅的登錄與追蹤,不產生會計分錄,也不輸出給會計系統;認列時點、科目、會計系統的進法都不在本包範圍。

- 申報與入帳兩個事件都存,各帶自己的日期(§2.1);應退稅額與申報退稅額兩欄都存,畫面上申報退稅額排在前面。這些是畫面與差異要用的,不是為了產生分錄。
- 差異:帳上不處理,不要求原因代碼,只記在 `DifferenceAmount` 與備註。差異跟著申報明細的 CAP# 與工廠走:每家工廠的差異 = 名下各列實際退稅金額合計 + 分到這家工廠的有效補款 − 這家工廠的應退稅額;BOL 的差異 = 已入帳工廠的差異合計 + 掛在 BOL 的有效補款;還沒入帳的工廠不算差異。差異落在那張 BOL 的出口月份;不分攤、也不集中到某一張 BOL。稅局事後補退了就登錄補款(T10),差異會變小;沒有補退的,差異就留在退稅單。

### 2.7 凍結看哪個日期

會寫入的 Service 方法開頭呼叫 `CheckFrozen(出口公司, 歸屬日)`(表中標「不檢查」的除外)。歸屬日 ≤ 這家出口公司最新關帳日就擋下;歸屬日是 NULL 就放行。

| 動作 | 歸屬日 |
|---|---|
| 建單、重算 | NULL(不動申報與入帳的資料,不擋) |
| 入帳登錄(上傳確認) | 申報日與入帳日都要檢查 |
| 作廢批次 | 批次的申報日、入帳日,以及這批工廠最早的實際退稅日都要檢查 |
| 修改實際退稅(T12) | 這家工廠原本與新的實際退稅日都要檢查 |
| 重複上傳覆蓋(T7) | 被覆蓋的舊批次:申報日、入帳日、這批工廠最早的實際退稅日;新批次照入帳登錄 |
| 新增補款 | 補款日(不看原批次的申報日與入帳日;原批次的月份關帳了,補款日沒關帳就能新增) |
| 取消補款 | 那個補款編號的補款日(同一個編號各列同一天) |
| 排程作廢草稿(BOL 取消) | NULL(只作廢 100,還沒有申報與入帳) |
| 排程重算部分已退的單裡還沒入帳的工廠 | NULL(不動已入帳工廠的申報與入帳資料) |
| 改備註 | 不檢查 |

新增與取消補款時,傳給 `CheckFrozen` 的出口公司取所屬退稅單的 `ExportCompany`(補款表不存出口公司,§2.2)。

### 2.8 預設值一覽

下列項目都已定案:原本在等人回覆的,一律照「做法」欄的預設定案(待確認 CheckList 第 58 項)。「#數字」是 Phase 5 文件待決表的編號、「CheckList 第 n 項」是待確認 CheckList 的項次,只供追溯,不必去讀。

| 項目 | 做法 | 日後要改時改哪裡 |
|---|---|---|
| #5 預計退稅日基準 | 出口起算付款日(分工總表 §2.11)+ 90 | T2 計算 |
| #6 應退稅額在哪一層算 | 逐張工廠發票算再加總 | T2 計算 |
| #8 幣別 | 依納入發票的幣別建單(§2.4),退稅單的 `Currency` 存那個幣別,不寫死人民幣;同一張 BOL 的發票幣別不一致就不建單,列出原因「發票幣別不一致」。目前三家出口公司都是人民幣 | T2 |
| 退稅率的來源(待確認 CheckList 第 52 項) | 照工作包 D 算 G 的取法逐品項取(§2.4);容許值與延遲天數仍放自建的 `C_PM_TaxRefund_Param` | T2 |
| CheckList 第 11 項:工廠到票日期(Excel AA 欄) | 不在本包:到票日存在 AP 的工廠發票層(工作包 F),大胖子表 AA 欄由 C 讀 AP;本包不存、不填、不顯示到票日 | 工作包 F、工作包 C |
| CheckList 第 16 項:工廠 claim(CR-FACTORY、DR-FACTORY 發票)的退稅 | 不納入,只納入 `TYPE = 'FACTORY'` 的發票 | T2 篩選 |
| 倉庫出口(轉艙)的訂單(待確認 CheckList 第 42 項) | 依原進倉工廠的金額算(§2.4);不沿用既有的 `CAP_GET_WEN_DATA_BY_EXPORT_TAX_RETURN_TJDC_SP_BY_WMS`(逐筆跑、每個 CAP# 約 5～11 秒,同一張原進倉 PO 供貨給兩張出貨單時會少算) | T2 |
| 免費樣品訂單(待確認 CheckList 第 62 項) | 不算退稅,照現行退稅 SP 排除(§2.4) | T2 篩選 |
| 納入哪些工廠發票 | 發票狀態 `Closed`、BOL 階段四種,與發票匯入程式相同(§2.4)。匯入程式另外還用設定檔限制訂單類型與 B/L Date 起日(`PBSCContext.cs` 第 237-240、271-273 行),本包沒有套用 | T2 篩選 |
| 出口公司下拉的清單來源與顯示 | 寫在 `appsettings.json` 的設定值,每一筆是顯示名稱加出口公司代碼:`NBZH ( CAP-NB )` 對 NBCP-E、`TJZHJ ( CAP-TJ )` 對 DJCP-E、`TJZYJ ( CAP-TJZYJ )` 對 TJZYJ-E。畫面顯示名稱,後端收與存的都是出口公司代碼。顯示和 AP 的 Company 下拉、工作包 C 的大胖子表相同 | T1 |
| 申報表格式依出口公司 | 照 `C_PM_TaxRefund_DeclFormat` 今天生效的那一筆(§2.2、§2.5);初值 NBCP-E 用 `NB`,TJZYJ-E、DJCP-E 用 `TJ` | 某家公司換格式:在 T3 的 Tax Refund Setting 新增一筆;多一種格式:加一個讀檔類別(T6) |
| 申報表的幣別 | 寧波、天津兩種申報表的金額都是人民幣;每種格式對應的幣別由程式定義(`NB`、`TJ` 都是 `RMB`,§2.5)。對到的退稅單(含確認入帳時補建的)幣別跟申報表不同時不能對應(§2.3 代碼 7) | T6 的讀檔類別與 `CheckBOL`;多一種格式時在新的讀檔類別定義幣別 |
| 留言 | 只用退稅單的備註欄,不做留言頁籤 | T4 |
| 申報表檔案 | 確認入帳時存成附件,掛在申報批次底下,不能刪 | T7、T8 |
| #10 整包下載 | 這期不做 | 本包不做 |
| #11 關帳日來源 | 自建 `C_PM_Close` | T5 |
| #14 撤回規則 | 不做單張撤回;登錄錯了重新上傳同一批次並確認覆蓋(T7),或由 `Tax Refund Manager` 作廢整個批次;那一批的工廠退回未申報,單依剩下的工廠回到 100 或 300(§2.3),留撤回紀錄。只改實際退稅日或金額時不必作廢批次,由 `Tax Refund Manager` 逐家工廠修改(T12) | T7、T9、T12 |
| #16 2024 退稅紀錄匯入 | 不匯入 | 本包不做 |
| #18 建單觸發點 | TaskService 排程每天凌晨跑,三家出口公司逐家:先檢查全部草稿與部分已退(BOL 取消的草稿作廢,其餘重算還沒入帳的工廠),再呼叫 `CreateByBLDate` 建單(B/L Date 從補建的起點到當天,下一列)。`CreateByBLDate` 只建還沒有退稅單的 BOL;PG 要補建別的區間時直接呼叫這支端點。查詢頁沒有建單按鈕 | T2、T11 |
| 上線順序(待確認 CheckList 第 54 項) | ① PG 呼叫 `CreateByBLDate` 補建近兩年 B/L Date 的 BOL(三家出口公司各一次);② 使用者從舊到新上傳過去兩年的申報表入帳(兼實地測試);③ 最後才設關帳日。Excel 的退稅紀錄不匯入。排程的建單起點設成補建的起點(兩年前)。`CreateByBLDate` 本來就能指定區間,程式不用為此另改 | §3 上線前置、T11 的排程設定 |
| #19 補登落在已關帳月(待確認 CheckList 第 56 項) | 擋下;保留月結凍結,關帳只開放給 `Tax Refund Manager` | T5 |
| #20 BOL 層實際退稅額(待確認 CheckList 第 51 項) | 申報明細逐列記實際退稅金額,預設等於可退税额;每家工廠的實際退稅額 = 名下各列加總 + 分到這家工廠的有效補款;BOL 的實際退稅額 = 已入帳工廠加總 + 掛在 BOL 的有效補款(下面「CheckList 第 9 項」那一列);差異跟著 CAP# 與工廠落在 BOL × 工廠(§2.6) | T6、T7、T10 |
| 使用者輸入的 CAP# 要不要記住,下次同一張報關單直接帶出 | 存在申報明細(`MatchMethod 1`);預覽時同一個報關單號先找 PBSC 海關預錄單,找不到再找以前輸入過、批次沒作廢的對應。下拉選的 CAP#(`MatchMethod 2`)不拿來當下次的自動帶出:兩張 BOL 都有同一家工廠時每次都要使用者選 | T6 `GetBOLNoByCustomNo`;改做法只改這一處 |
| 工廠稅籍號碼 | 用 PBSC 廠商主檔 `VENDOR.CompanyTaxId`,不另建對照表、不分出口公司。匯入時對不到,由使用者選工廠、按「是」只補空白並寫 `CAPLogs`(§2.2 末段) | T6 |
| 進倉 BOL | `SHIP_TO_COUNTRY = 'CHINA'` 的 BOL 不建退稅單(§2.4) | T2 篩選 |
| 重算按鈕 | 畫面沒有;排程每天重算。`POST TaxRefund/Recalculate` 保留給 PG | T2、T3 |
| 對到的 BOL 還沒有退稅單 | 確認入帳時照 T2 的規則替它補建;補建不了就不能確認,預覽顯示原因(§2.3 代碼 6)。補建得了、但補建出來的幣別跟申報表不同,也不能確認(§2.3 代碼 7) | T6、T7 |
| CheckList 第 9 項:退稅少收後,稅局補退 | 不重新上傳申報表,也不動原批次:在退稅單底下登錄補款(`C_PM_TaxRefund_Supplement`),一次補款依分配寫成幾列、共用補款編號(T10)。實際退稅額 = 批次入帳金額 + 有效補款合計,差異跟著重算;實際退稅日維持各工廠的入帳日,補款日另外記。`Tax Refund User` 可以新增,只限有工廠已入帳(300、400)的單,補款日要晚於分到的工廠的入帳日、不能晚於今天、金額大於 0、說明必填。補款金額不設上限:補超過少收的差額時不擋,差異變成正數,超過容許值就照 §2.9 第 3 條上底色。不能修改,登錄錯了由 `Tax Refund Manager` 取消(原因必填)後重新新增。凍結看補款日(§2.7)。這一批的工廠有有效補款,或這張 BOL 有掛在 BOL 的有效補款時,不能作廢批次,要先取消補款。稅局沒有補退的,差異留在退稅單。一個批次仍然只登錄一次入帳;同一張 BOL 的其他工廠可以入新批次,已入帳的工廠不能再入(§2.3 代碼 11) | T10;作廢批次的擋法在 T9 |
| 使用者填的日期不能晚於今天 | 上傳確認時的申報日、入帳日(T7),新增補款時的補款日(T10),都不能晚於今天;等於今天可以。「今天」用伺服器日期,不用瀏覽器時間(同 §2.9 的講法)。前端先檢查並提示,後端再檢查一次,直接打 API 也被擋 | T7 `RegisterBatches`、T10 `AddSupplement` |
| #21 差異容許值的幣別 | 參數存金額,一家出口公司的一種幣別一筆,單位就是那一筆的 `Currency`;依退稅單的出口公司與幣別,取今天生效的那一筆(§2.2、§2.9)。初值:三家出口公司各一筆 `RMB`,以 1 美元按當月匯率換算後取整(例如 7),不每日浮動。日後出現別種幣別的退稅單時,在參數視窗替那個幣別新增一筆;新增以前,那個幣別的單不上底色,畫面提示「尚未設定退稅參數」 | T3 參數視窗;值改了、多一種幣別都不用改程式 |
| 延遲天數 | 跟差異容許值存在同一筆參數,同樣依出口公司與幣別取;預設 0 天 | T3 參數視窗 |
| #22 出口月份怎麼歸月(待確認 CheckList 第 58 項) | 用會計月份:B/L Date 落在 `C_PM_AccountingPeriod` 哪個月就算哪個月(分工總表 §2.10)。對照表還沒有那個月份時(待確認 CheckList 第 7 項補齊),暫用 B/L Date 的日曆月,畫面標「暫用日曆月」 | T8 |
| 查詢頁第一層的出口金額(美元) | 本期不顯示:工作包 C 這一期不取美金欄(H、I、L、P、Q)。互動雛型有這一欄,數字是示意 | T8 加欄 |

另外要知道:本包的工廠貨款取自 PBSC 工廠發票,大胖子表 Y 欄取自 AP 的工廠 Payable(分工總表 §2.8),兩邊可能有少數不同〔推導〕(匯進 AP 時略過了找不到 Item 的列、使用者在 AP 改過金額、匯入後 PBSC 發票又異動)。實際筆數沒有用資料比對過;測試時看到差異,記下 BOL 與金額回報 Steve,不要為了對齊去讀 AP 的資料。

### 2.9 清單的底色規則

老闆指定:退稅延遲、實際金額或日期與預計不同時,畫面加底色(AR Past Due 的概念)。這是使用者進畫面才看到的標示,不是主動通知。規則如下,查詢頁三層照做,上傳預覽視窗用第 3 條;C 包的 CoverSheet II 用同一套規則與同一組參數:

1. 逐家工廠判斷(工廠層 `Status = 1`):還沒入帳的工廠,今天 > 這家工廠的預計退稅日 + 延遲天數 → 延遲。BOL 列有任一家工廠延遲 → 整列延遲底色;BOL 展開表(T3)是那家工廠的那一列。
2. 逐家工廠判斷:已入帳的工廠,實際退稅日 > 這家工廠的預計退稅日 + 延遲天數 → 入帳晚了。BOL 列有任一家工廠入帳晚了 → 最後實際退稅日那一格底色;展開表是那家工廠的實際退稅日那一格。
3. |差異| > 差異容許值 → 差異那一格底色。退稅單用 `DifferenceAmount`,BOL 展開表的工廠列用工廠層的 `DifferenceAmount`;上傳預覽的批次列用實際退稅金額 − 可退稅金額,明細列用該列實際退稅金額 − 可退税额。
4. 預計退稅日是 NULL 的工廠不套第 1、2 條,改在預計退稅日那一格顯示警示色(§2.4);BOL 列與工廠列各看自己的預計退稅日。應退稅額是 NULL 的,應退稅額那一格同樣顯示警示色;入帳後差異是 NULL,不套第 3 條。狀態 0 不套任何底色。
5. 查詢頁的月份列與申報列是多張單的彙總:群組裡任一張符合第 1 條 → 整列延遲底色;任一張符合第 2 條 → 最後實際退稅日那一格底色;第 3 條用群組的差異合計。同一個月有兩種幣別而分成兩列時(T8),一列是一個群組,各算各的。

容許值與延遲天數怎麼取(本文各處都照這一段,後端的取法寫在 T3 的 `GetCurrentParam`):

- 取 `C_PM_TaxRefund_Param` 裡出口公司與幣別都相同、今天生效的那一筆(`Status = 1`、`EffectiveFrom` ≤ 今天的最新一筆)。容許值與延遲天數都用這一筆;容許值的單位就是那一筆的 `Currency`。
- 幣別用哪一個:
  - 退稅單(BOL 清單視窗、補款視窗):這張單的 `Currency`。
  - 查詢頁的月份列與申報列:一列只有一種幣別(第 5 條),用那一列的幣別。
  - 上傳預覽視窗:用申報表的幣別,也就是申報表格式對應的幣別(§2.5)。能確認入帳的批次,對到的退稅單都是這個幣別(§2.3 代碼 7)。
- 查不到那一筆(這家出口公司的這個幣別還沒設定,或生效日都晚於今天)→ 那個幣別的資料第 1～3 條都不套,並在畫面上方提示「尚未設定退稅參數」,後面帶出查不到的幣別代碼,例如「尚未設定退稅參數:USD」。查得到的幣別照常上底色。
- 「今天」用伺服器日期(API 回傳),不用瀏覽器時間。

### 2.10 程式放哪裡、照誰寫

各 Todo 的「要改的地方」只寫該 Todo 特有的內容;共通的寫法在這裡,不逐項重複。

後端(`D:\Source Code\WEB\PBSC.CAP.WebApi\`;寫法守則在分工總表 §2.12,repo 的 `CLAUDE.md` 不在 git 裡,下文標「`CLAUDE.md`」的查證出處就是那份):

- 方案兩個專案:`PBSC.CAP.WebApi`(netcoreapp3.1〔查證〕`PBSC.CAP.WebApi\PBSC.CAP.WebApi.csproj` 第 4 行)與 `PBSC.CAP.WebApi.Repository`。兩個都是 SDK-style,新檔不用加進 csproj〔代理〕。建置 `dotnet build PBSC.CAP.WebApi.sln`;沒有單元測試專案〔查證〕(`CLAUDE.md`)。本包的幣別判斷要用單元測試測(T2、T6),測試程式放哪裡由負責人決定(T2 第 4 點第 2 步)。
- 本包的新檔放這些位置:

| 層 | 位置 | 本包的檔 |
|---|---|---|
| Controller | `PBSC.CAP.WebApi\Controllers\` | `TaxRefundController.cs`(路由 `TaxRefund/…`) |
| Service | `PBSC.CAP.WebApi\Services\TaxRefund\` | `TaxRefundService`、`TaxRefundBatchService`、`TaxRefundCloseService`;申報表讀檔類別 `TaxRefundDeclarationReaderNB`、`TaxRefundDeclarationReaderTJ`(一種格式一個,T6);幣別判斷的靜態類別 `TaxRefundCurrencyHelper`(不碰資料庫,T2、T6) |
| Service 介面 | `PBSC.CAP.WebApi\Interface\Services\` | 三個 Service 各自的 `I…`;兩個讀檔類別共用一個介面 `ITaxRefundDeclarationReader` |
| 請求與回應類別 | `PBSC.CAP.WebApi\Model\TaxRefund\` | 各端點的 Request、Response |
| Repository | `PBSC.CAP.WebApi.Repository\Repository\` | `TaxRefundRepository`、`TaxRefundFactoryRepository`、`TaxRefundInvoiceRepository`、`TaxRefundBatchRepository`、`TaxRefundBatchLineRepository`、`TaxRefundSupplementRepository`、`TaxRefundParamRepository`、`TaxRefundDeclFormatRepository`、`TaxRefundCloseRepository` |
| Repository 介面 | `PBSC.CAP.WebApi.Repository\Interface\` | 上列各自的 `I…` |
| 資料類別 | `PBSC.CAP.WebApi.Repository\Entity\` | 九張表各一個 `<表名>Entity`,屬性與資料表欄位一一對應(命名照 `B_Customs_Declaration_SummaryEntity.cs`) |
| 查詢條件 | `PBSC.CAP.WebApi.Repository\Parameters\` | 清單查詢的條件類別 |
| 列舉 | `PBSC.CAP.WebApi.Repository\Enums\TaxRefund\` | 五個列舉:§2.3 的三個,加上工廠發票快照與工廠層的狀態(§2.2) |

- Controller 寫法照 `PBSC.CAP.WebApi\Controllers\ChinaCustomController.cs`〔查證〕:類別掛 `[Route("[controller]")]`、`[ApiController]`、繼承 `BaseController`(第 13-15 行);每個 action 掛 `[AuthorizeToken]`、`[HttpPost("…")]`、`[ApiExplorerSettings(GroupName = "Public")]`,本體 `return base.GenerateResult(() => _Service.Xxx(request));`(第 33-49 行)。回傳統一包成 `{ Success, Message, Type, Content }`。
- 規則不通過時怎麼回給前端:`BaseController.GenerateResult`(`PBSC.CAP.WebApi\Controllers\BaseController.cs` 第 49-72 行)只要沒丟例外就回 `Success = true`〔查證〕;丟例外會走全域的錯誤處理(`CLAUDE.md` 的 Exception handling)。本包統一做法:每個寫入端點的 `Content` 用同一個結果類別 `TaxRefundActionResultModel`(`IsSuccess`、`Message`、需要時帶資料),規則不通過回 `IsSuccess = false` 與給使用者看的訊息,不用例外表達業務規則。下文說「回失敗訊息」都是指這個。
- 給使用者看的訊息(略過原因、失敗訊息、畫面上的提示)一律用英文,和現有 Web API 一致。本文為了說明,訊息都用中文寫(例如「發票幣別不一致」);實作時換成意思相同的英文,用字由 Will 決定。「怎麼測」裡寫的訊息文字同樣只表示意思。
- 唯讀 token 只能呼叫標了 `[ReadOnlyAllowed]` 的 action〔查證〕(`PBSC.CAP.WebApi\AuthorizationFilter.cs` 第 62-65、106-108 行)。本包所有 action 都不標,查詢也一樣:退稅是財務資料,不開放唯讀 token(待確認 CheckList 第 45 項)。
- 登記:Repository 加在 `PBSC.CAP.WebApi\ConfigureAndDI.cs` 的 `AddRepositories()`(第 51 行起)、Service 加在 `AddServices()`(第 152 行起),一律 `AddScoped`〔查證〕(例:第 99、178 行)。加在各自清單的最後,前後加註解 `// PBSCC-6714 開始`、`// PBSCC-6714 結束`。
- Repository 繼承 `AbstractRespository`(原本的拼字,`PBSC.CAP.WebApi.Repository\Abstract\AbstractRespository.cs`),用 Dapper,每個方法 `using (var conn = this.CreateConnection())`;只有一條連線 `ESConnectionString`,連的是 capbarbell〔查證〕(同檔第 15、30 行)。
- IN 清單用 `PBSC.CAP.WebApi.Repository\Extension\InListExtension.cs` 的 `parameters.InList(欄位, 參數名, 清單)`〔查證〕(第 29-44 行):它把清單收成一個參數,不受 2,100 個參數上限影響;清單是空的會丟例外,呼叫前先判斷,空的就直接回傳空結果。
- 交易:Service 用 `IConnectionHelper` 開連線與交易,把 `(conn, trans)` 傳進 Repository 的方法,寫法照 `PBSC.CAP.WebApi\Services\BillOfLadingUpdateService.cs` 第 40-70 行與 `PBSC.CAP.WebApi.Repository\Repository\BillOfLadingUpdateRepository.cs` 第 14-24 行〔查證〕。需要放進交易的 Repository 方法另寫一個收 `(IDbConnection, IDbTransaction)` 的版本。所有表都在同一個庫、同一條連線,不需要 `TransactionScope`。
- 字串參數:這個專案把 Dapper 的字串預設對應成 varchar(`DbType.AnsiString`)〔查證〕(`CLAUDE.md` 的 Database 一節)。寫入 nvarchar 欄位(`Remark`(含補款的說明)、`TaxpayerName`、`ProductName`、`SourceFileNames`、撤回原因、補款的取消原因 `CancelReason`)時,參數要明確指定 `DbType.String`,否則中文會變成問號。
- 取目前帳號:`("" + _HttpContextAccessor.HttpContext.Items["_pbsc_user_account"]).Trim()`〔查證〕(`PBSC.CAP.WebApi\Services\ChinaCustomService.cs` 第 187 行)。`CreatedBy`、`ModifiedBy`、`LastRollbackBy` 都填它。
- 取目前帳號的角色:`IWebUserRoleService.GetUserRole()`〔查證〕(`PBSC.CAP.WebApi\Services\WebUserRoleService.cs` 第 44-70 行)。後端目前沒有依角色擋 action 的現成寫法〔代理〕(`[AllowedRoles]` 只在還沒合併的分支),本包在 Service 方法裡自己檢查(T5、T9、T10)。
- 後端沒有分頁、也沒有後端產生 Excel 下載的先例〔代理〕;清單一次回傳,Excel 由前端產生(樣本專案用 exceljs)。
- 程式內的異動註解寫 `PBSCC-6714`;commit 訊息格式「PBSCC-6714 E T<n>:<做了什麼>」。

前端(照 Shipment Mgmt 的做法):

- 樣本是 `D:\git\ContainerArrangement-Frontend\`(先讀它的 `CLAUDE.md`):React 18、react-scripts、MUI 5、react-query 4、axios、exceljs〔查證〕(`package.json`),共用元件是 repo 內的 `src\CapMUI\`。一個功能一個 repo;退稅另開一個前端專案,repo 開在 GitHub 組織 `bltwcp-cap`、由 Will 自行建立,測試站台網址也由 Will 自行處理(§3;分工總表 §2.12)。
- 呼叫 API 時 header 帶 `token`,寫法在樣本的 `src\api\_common\common.tsx`、`src\api\_common\useApi.tsx`;API 位址在執行時讀站台根目錄的 `config.json`,寫法在 `src\utils\_common\envConfig.ts`〔代理:三個檔存在已確認,內容沒有逐行讀〕。
- 查詢頁(查詢列加表格)照樣本的 `src\TableViews\_common\ShipmentSummary\ShipmentSummary.tsx` 與 `ShipmentSummarySearchBar.tsx`;查詢用的 hook 照 `src\api\_common\useSummaryData.tsx`〔代理:檔案存在已確認,內容沒有逐行讀〕。
- 寫入類的按鈕照樣本 repo 根目錄 `CONTRIBUTING.md` 第 2 節做(一律用 `ActionButton`,分工總表 §2.12),避免連點送出兩次。
- 權限一律以後端檢查為準。樣本的 `src\utils\_common\permissionsUtils.ts` 有一個 `DEV_GET_USER` 會無條件替所有人加上角色(Steve 讀過),不要照抄;前端只依後端回傳的旗標決定按鈕要不要顯示。
- PBSC 入口頁照 `D:\Source Code\WEB\ProductionPBSC\Module\React\ContainerArrangement\LinkTo.aspx(.cs)`〔查證〕(`LinkTo.aspx.cs` 第 5-24 行):繼承 `CAPBasePage`,`base.Token.GetToken()` 取 token,讀 `Web.config` 的 `PBSC.CAP.React.<功能>.MainPageUrl`,組成 `{網址}?token={token}` 開新分頁。選單在資料庫的 WebSiteMap 表〔代理〕,要交 SQL 腳本。

SQL 腳本:

- 建表腳本放 `D:\Source Code\~SQL\~Table\TABLE <表名>.sql`,檔頭照 `D:\Source Code\~SQL\Table Temple.sql`;腳本開頭寫 `USE CAPBARBELL;` 與 `GO`。字串常值有中文時加 `N` 前綴。

## 3. 開工前提

- **不准連正式機,包括唯讀查詢;需要時先問 Steve。** PBSC 的 Web API 測試機用 1234 埠;同一台的 9923 埠背後是正式資料庫,不要用(分工總表 §2.1)。
- 分支:後端在 `D:\Source Code\WEB\PBSC.CAP.WebApi\`(git,GitHub 組織 `bltwcp-cap`),用該 repo 的 `/new-branch` 從 `origin/master` 切 `feature/PBSCC-6714`。
- 先前在 DEV 的 AP 站台做過的 Tax Refund 頁籤(程式不在 git)、DEV 上舊設計留下的 `C_PM_` 表與 AP 站台上的舊程式:已做的邏輯要不要搬過來、舊表與舊程式怎麼處理,由負責人自行決定。DEV 的 AEP 庫有舊設計的 `C_PM_TaxRefund`、`C_PM_TaxRefund_Batch`、`C_PM_TaxRefund_BatchLine`、`C_PM_TaxRefund_Param`、`C_PM_TaxRefund_Payable`、`C_PM_Close`(2026-11-09 建〔查證 2026-11-23〕),和本包要建在 CAPBARBELL 的表同名:T1 建表與驗證時確認連的是 CAPBARBELL;要清 AEP 的舊表時,不要動到同庫工作包 D 的 `C_PM_ExportInvoiceFactory`,刪之前先通知 Steve(分工總表 §2.12)。
- 退稅前端的 repo 與測試站台網址由 Will 自行處理(repo 開在 `bltwcp-cap`,分工總表 §2.12)。DEV 的 PBSC 站台位置(T3 第 8 步要用)與 PBSC Web API 的 DEV 位址寫在分工總表 §2.12。開工前要向 Steve 拿的只有 PBSC Web API 的 DEV 設定值(連線與服務網址;設定檔不在 git 裡,分工總表 §2.12「設定檔」)。
- 原始碼從哪裡取、要裝的工具、CapMUI 用哪一份、設定檔、推送與 PR:分工總表 §2.12。
- 角色:`Tax Refund User`、`Tax Refund Manager`(§2.1)由 Steve 在 DEV 與正式站建立並指派人員。DEV 的測試帳號(一個有 `Tax Refund Manager`、一個只有 `Tax Refund User`)由負責人自行準備。本文不寫帳密。
- PBSC 站台 `D:\Source Code\WEB\ProductionPBSC\` 是 SVN 工作副本(資料夾內有 `.svn`),`Web.config` 有進版控;T3 的入口頁與設定鍵照 SVN 的方式提交,部署方式由負責人自行決定。
- DEV 的 CAPBARBELL 有建表權限;沒有就請 Steve 代建。
- 出口起算付款日的規格在分工總表 §2.11,還沒定案:付款天數取 PBSC 的付款條件已定;大胖子表自己的規則(週六起算、再加 3 天、60 天用 56)要不要保留,等 Fizz 跟使用者確認(待確認 CheckList 第 30 項)。定案前先照 §2.11 的暫定規則做。
- 工廠入帳以後就不再重算那家工廠的出口起算付款日與預計退稅日(§2.3)。如果本包上線後 §2.11 才定案、規則有變,已入帳的工廠要另外處理;遇到時回報 Steve,不要自己改資料。
- 共用的計算類別 `PBSC.CAP.WebApi\Services\CoverSheetII\ExportPaymentDateService` 目前還不存在〔查證〕(2026-11-16 該資料夾不存在)。這個類別由 Will 先單獨開一張小 PR 只放它,Steve 合進 `PBSC.CAP.WebApi` 的 master(待確認 CheckList 第 53 項)後,C、E 的分支再從 master 取得;本包做 T2 之前先開這張 PR。2026-11-23 GitHub 上所有分支都還沒有這個類別〔查證〕。
- 正式站上線順序:先建好本包的表,工作包 C 才能上含 T7(讀本包的表)的版本(待確認 CheckList 第 53 項)。
- 上線前置(正式站建表、`C_PM_TaxRefund_Param` 初值(三家出口公司各一筆,幣別 `RMB`)、各出口公司的申報表格式初值 `C_PM_TaxRefund_DeclFormat`、角色、選單、設定鍵、前端網址、排程專用帳號與 token、排程的建單起點)由 Steve 執行;本包在完成回報列出清單(§6)。上線時照 §2.8「上線順序」那一列:PG 補建近兩年的 BOL、使用者從舊到新上傳過去兩年的申報表入帳、最後才設關帳日,由 Steve 安排。

## 4. Todo

### T1 退稅資料表與後端骨架:建表、資料類別、Repository、Service、Controller、登記

1. **要做什麼**:在 CAPBARBELL 建 §2.2 的九張表,後端加對應的資料類別、Repository、Service、Controller 並登記,讓之後的 Todo 只要補方法。
2. **改完使用者看到什麼**:操作與畫面不變。DEV 的 CAPBARBELL 多九張表,方案能編譯,Swagger 多一組 `TaxRefund` 端點(目前只有一支 `InitialOption`)。
3. **資料範例**:見 §2.2。
4. **要改的地方**:
   1. 建表腳本:在 `D:\Source Code\~SQL\~Table\` 新增 `TABLE C_PM_TaxRefund.sql`、`TABLE C_PM_TaxRefund_Factory.sql`、`TABLE C_PM_TaxRefund_Invoice.sql`、`TABLE C_PM_TaxRefund_Batch.sql`、`TABLE C_PM_TaxRefund_BatchLine.sql`、`TABLE C_PM_TaxRefund_Supplement.sql`、`TABLE C_PM_TaxRefund_Param.sql`、`TABLE C_PM_TaxRefund_DeclFormat.sql`、`TABLE C_PM_Close.sql`。欄位與索引照 §2.2,檔頭與開頭的 `USE` 照 §2.10。`C_PM_TaxRefund.Currency` 與 `C_PM_TaxRefund_Param.Currency` 都建成 varchar(30);`C_PM_TaxRefund_Param` 的唯一索引命名 `IX_U_C_PM_TaxRefund_Param_Company_Cur_From`,鍵欄依序是 `ExportCompany`、`Currency`、`EffectiveFrom`,篩選條件 `Status = 1`(§2.2)。寫之前先在 DEV 查來源欄位的型別與長度:`BOL_NO`、`EXPORT_COMPANY`、`INV_NO`、`VENDOR_NO` 四個,新表照用;`VENDOR.CompanyTaxId` 是 T6 代為補稅籍號碼要寫的欄,型別與長度一起查(§2.2 末段);幣別的兩個來源欄位 `FOREIGN_CURRENCY`、`Ref_Currency` 只用來確認 DEV 的長度沒有超過 30(§2.2 的依據是正式站的欄位定義),超過就回報 Steve:
      ```sql
      -- CAPBARBELL(DEV)
      SELECT TABLE_NAME, COLUMN_NAME, DATA_TYPE, CHARACTER_MAXIMUM_LENGTH
      FROM   INFORMATION_SCHEMA.COLUMNS
      WHERE  (TABLE_NAME = 'PO_BOL' AND COLUMN_NAME IN ('BOL_NO', 'EXPORT_COMPANY'))
          OR (TABLE_NAME = 'PO_INVOICE_HEADER' AND COLUMN_NAME IN ('INV_NO', 'VENDOR_NO', 'FOREIGN_CURRENCY', 'Ref_Currency'))
          OR (TABLE_NAME = 'VENDOR' AND COLUMN_NAME = 'CompanyTaxId');
      ```
      在 DEV 的 CAPBARBELL 執行九個腳本,並在 DEV 寫入 `C_PM_TaxRefund_DeclFormat` 的初值(NBCP-E 用 `NB`;TJZYJ-E、DJCP-E 用 `TJ`;`EffectiveFrom` 填不晚於今天的日期、`Status` 1),T6 的測試要用。
   2. 資料類別:`PBSC.CAP.WebApi.Repository\Entity\` 新增九個 `<表名>Entity.cs`,屬性名稱與資料表欄位完全相同。
   3. 列舉:`PBSC.CAP.WebApi.Repository\Enums\TaxRefund\` 新增 `TaxRefundStatusEnum`(含部分已退)、`TaxRefundFactoryStatusEnum`、`TaxRefundInvoiceStatusEnum`、`TaxRefundBatchStatusEnum`、`TaxRefundLineMatchStatusEnum`(含代碼 8～11,不放 5),數值照 §2.2、§2.3。
   4. Repository:照 §2.10 的位置新增九個 Repository 與介面。這一步先各放「依 UID 取一筆」「新增」「依 UID 更新」三類方法,寫入方法都提供收 `(conn, trans)` 的版本。nvarchar 欄位的參數照 §2.10 指定型別。
   5. Service:新增 `TaxRefundService`、`TaxRefundBatchService`、`TaxRefundCloseService` 與介面,建構子注入需要的 Repository、`IConnectionHelper`、`IHttpContextAccessor`。
   6. Controller:新增 `TaxRefundController`,先做一支 `GET TaxRefund/InitialOption`:回傳出口公司清單(每一筆有顯示名稱與出口公司代碼)、§2.3 各列舉的代碼與名稱、伺服器今天的日期(T5 會再加一個角色旗標)。出口公司清單先讀 `appsettings.json` 新增的設定 `TaxRefund:ExportCompanies`,每一筆是顯示名稱加出口公司代碼,初值 `NBZH ( CAP-NB )` 對 NBCP-E、`TJZHJ ( CAP-TJ )` 對 DJCP-E、`TJZYJ ( CAP-TJZYJ )` 對 TJZYJ-E(§2.8);設定的寫法比照工作包 C 的 Company 設定,鍵名與結構由 Will 決定。
   7. 登記:`ConfigureAndDI.cs` 照 §2.10 加在 `AddRepositories()`、`AddServices()` 的最後。
   8. 結果類別:`PBSC.CAP.WebApi\Model\TaxRefund\TaxRefundActionResultModel.cs`(§2.10)。
5. **不要做的事**:
   - 不改 PBSC 既有資料表的結構,也不加實體 FK:`PO_BOL`、`PO_INVOICE_HEADER` 是 PBSC 全系統共用的表,動它們的影響範圍遠大於新增表(分工總表 §2.2)。
   - 不連 AEP 資料庫、不呼叫 AP 的 API:本包只用 PBSC 的資料(架構調整結論 §1 第 6 條)。
   - `ConfigureAndDI.cs` 只加在清單最後,不調整既有行的順序:這個檔別的功能也在改,合併時才不會衝突。
6. **怎麼測**:
   1. `dotnet build PBSC.CAP.WebApi.sln` → 0 個錯誤。
   2. DEV CAPBARBELL:
      ```sql
      -- CAPBARBELL(DEV)
      SELECT name FROM sys.tables WHERE name LIKE 'C[_]PM[_]TaxRefund%' OR name = 'C_PM_Close' ORDER BY name;
      SELECT i.name, i.is_unique, i.filter_definition FROM sys.indexes i WHERE i.object_id = OBJECT_ID('C_PM_TaxRefund');
      SELECT ExportCompany, DeclFormat, EffectiveFrom, Status FROM C_PM_TaxRefund_DeclFormat ORDER BY ExportCompany;
      SELECT TABLE_NAME, COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
      WHERE  TABLE_NAME IN ('C_PM_TaxRefund_Invoice', 'C_PM_Close') ORDER BY TABLE_NAME, ORDINAL_POSITION;

      -- 退稅單與參數表的 Currency 長度
      SELECT TABLE_NAME, COLUMN_NAME, DATA_TYPE, CHARACTER_MAXIMUM_LENGTH FROM INFORMATION_SCHEMA.COLUMNS
      WHERE  TABLE_NAME IN ('C_PM_TaxRefund', 'C_PM_TaxRefund_Param') AND COLUMN_NAME = 'Currency' ORDER BY TABLE_NAME;

      -- 參數表唯一索引的鍵欄與篩選條件
      SELECT i.name, i.is_unique, i.filter_definition, ic.key_ordinal, c.name AS KeyColumn
      FROM   sys.indexes i
             JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
             JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
      WHERE  i.object_id = OBJECT_ID('C_PM_TaxRefund_Param') AND i.is_unique = 1 AND i.is_primary_key = 0
        AND  ic.is_included_column = 0
      ORDER BY i.name, ic.key_ordinal;

      -- 工廠層的唯一索引
      SELECT i.name, i.is_unique, c.name AS KeyColumn
      FROM   sys.indexes i
             JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
             JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
      WHERE  i.object_id = OBJECT_ID('C_PM_TaxRefund_Factory') AND i.is_unique = 1 AND i.is_primary_key = 0
      ORDER BY i.name, ic.key_ordinal;
      ```
      → 9 張表;`C_PM_TaxRefund_DeclFormat` 有三家出口公司各一列;`C_PM_TaxRefund` 的 `BOL_NO` 索引 `is_unique = 1`、篩選條件 `([Status]<>(0))`;第四段的欄位與 §2.2 相同:`C_PM_TaxRefund_Invoice` 沒有工廠、發票日、原進倉 CAP# 的欄位,`C_PM_Close` 除了共通欄位只有 `ExportCompany`、`ClosingDate`;第五段兩列都是 `varchar`、長度 30;第六段三列,索引名稱都是 `IX_U_C_PM_TaxRefund_Param_Company_Cur_From`、篩選條件 `([Status]=(1))`,鍵欄依序是 `ExportCompany`、`Currency`、`EffectiveFrom`;第七段兩列,同一個索引,鍵欄依序是 `TaxRefundUID`、`VENDOR_NO`。
   3. 本機跑起 API,用 Swagger 或 Postman 帶有效的 `token` 呼叫 `GET TaxRefund/InitialOption` → `Success = true`,內容有三家出口公司(各有顯示名稱與出口公司代碼)與各列舉;不帶 `token`、或用唯讀 token → 401。
   4. 不該變的:既有的 `ChinaCustom`、`ContainerArrangement` 端點照常回應(登記沒有被破壞)。
7. **背景**:多出 `C_PM_TaxRefund_BatchLine`,是因為差異要能展開明細逐筆看,實際退稅金額逐列記錄、使用者輸入的 CAP# 也存在明細(Phase 5 文件 §二-6;互動雛型)。`C_PM_TaxRefund_Supplement` 記入帳後稅局補退的款項(T10)。多出 `C_PM_TaxRefund_Factory`,是因為實際退稅的最小單位是 BOL × 工廠:會計 Excel 同一個 CAP# 的不同工廠分在不同月份申報,天津申報檔一個 CAP# × 一家供貨方只有一張增值稅發票(T6 背景)。`DifferenceReasonCode` 沒有建,因為會計已答差異不要原因代碼(Phase 5 文件 §三-2 Q3)。表建在 CAPBARBELL、BOL 直接讀 `PO_BOL`、快照改記工廠發票,是架構調整結論 §2「E」的方向。

### T2 退稅單建單與計算:依 B/L Date 區間建單、草稿重算、每天檢查草稿

1. **要做什麼**:依出口公司與 B/L Date 區間,替有工廠發票、還沒有退稅單的 BOL 建草稿退稅單與工廠層,建單時把 §2.4 的數字算好存下;還沒入帳的工廠可以重算,BOL 取消時作廢草稿。
2. **改完使用者看到什麼**:畫面上沒有建單與重算按鈕,建單與重算由排程(T11)或 PG 直接呼叫端點;這一步做完,DEV 的 `C_PM_TaxRefund` 與 `C_PM_TaxRefund_Factory` 有資料,同一張 BOL 的 R、S、T、Z 與 Excel 大胖子表一致;進倉 BOL(`SHIP_TO_COUNTRY = 'CHINA'`)沒有退稅單。預期中的差異:
   - Excel Y 欄有人工尾差調整的列,S 會差幾分錢,系統以 PBSC 工廠發票金額為準。
   - Excel 同一個 CAP# 加工廠分成「報關」與「船后」兩列時,PBSC 的工廠發票金額是兩列的合計(架構調整結論 §5.2 以正式站資料比對過 13 組),系統只有一個數字。
   - 品項的退稅率不是同一個值時,退稅單的退稅率顯示「多種」,Excel 的 R 欄只有一個值。
3. **資料範例**:見 §2.4 的計算範例。轉艙(示意):出口 CAP# HCH38-061 的工廠發票只有倉庫 TJDC 一張 → 不算這張;改成原進倉 CAP# TJ37-032、TJ37-038、TJ37-066 底下的原進倉工廠發票各一列(`SourceType 1`,`INV_NO` 是原進倉工廠發票的發票號),金額 = 出貨數量 × 原進倉發票的換算後單價(§2.4)。例如原進倉發票明細 `UNIT_AMT` 7.50、表頭 `Ref_Exchange_Rate` 7.1,這張 BOL 出貨 100 個 → 換算後單價 53.25,這一列 5,325.00;`Ref_Exchange_Rate` 是 1 時,換算後單價就是 `UNIT_AMT`。原進倉 CAP# 不存在快照,要看時用 `INV_NO` 串回去取(§2.2)。幣別(示意):這張 BOL 納入的發票都判成 `RMB` → 退稅單 `Currency` 存 `RMB`;其中一張判成 `USD` → 不建單,略過原因「發票幣別不一致」。
4. **要改的地方**:
   1. 前提:T1 完成;`ExportPaymentDateService` 已在 master(§3)。
   2. 幣別的寫法:引用正式站的查證(§2.4「幣別」那一條):三家出口公司的工廠發票照 §2.4 的規則判出來都是人民幣,寫法只有 `RMB` 一種,沒有 `CNY` 之類的別種寫法。寫程式前不必在 DEV 另外確認幣別的寫法,也不必把結果交給 Steve。
      - 程式不拿幣別去跟某個固定的字比,也不設預設值:照 §2.4 判出每張納入發票的幣別,只比「同一張 BOL 的納入發票是不是同一種」。
      - 是同一種 → 退稅單的 `Currency` 存判出來的那個字(現有資料會是 `RMB`)。
      - 這段判斷寫成不碰資料庫的純方法:靜態類別 `TaxRefundCurrencyHelper`(放 `PBSC.CAP.WebApi\Services\TaxRefund\`)的 `ResolveCurrency(invoices)`。輸入是一組納入發票,每張只帶三個值:`Ref_Exchange_Rate`、`Ref_Currency`、`FOREIGN_CURRENCY`;方法裡照 §2.4 判出每張的幣別(`FOREIGN_CURRENCY` 是 NULL 時當 `USD`),回傳兩種結果之一:判出來的那一個幣別,或「不一致」(兩種以上)。方法不讀資料庫、不讀設定,也不依賴其他 Service。
      - 第 8 步 `CreateOne` 與第 10 步 `Recalculate` 都呼叫這個方法,不各寫一份;怎麼測第 12 步用假資料直接呼叫它,不改 DEV 的 `PO_INVOICE_HEADER`。
      - 測試程式放哪裡(新增測試專案,或其他不進正式建置的做法)由負責人決定,在完成回報說明;這個方案目前沒有單元測試專案(§2.10)。
   3. `TaxRefundRepository.GetFactoryInvoiceLines(exportCompany, blDateFrom, blDateTo, bolNo)`:回傳 BOL、發票表頭與明細的平面列,`bolNo` 有值時只查那一張。
      ```sql
      SELECT  B.BOL_NO, B.EXPORT_COMPANY, B.EXPORT_REFERENCE, B.BILL_OF_LADING_DATE,
              H.INV_NO, H.VENDOR_NO, H.VENDOR_NAME, H.INVOICE_DATE,
              CASE WHEN ISNULL(V.BelongsToLoc, '') <> '' THEN 1 ELSE 0 END AS IsWarehouse,
              H.Ref_Exchange_Rate, H.Ref_Currency, ISNULL(H.FOREIGN_CURRENCY, 'USD') AS FOREIGN_CURRENCY,
              D.DETAIL_ID, D.DESCRIPTION, D.QUANTITY,
              CAST(D.UNIT_AMT * H.Ref_Exchange_Rate AS DECIMAL(16,8)) AS UNIT_AMT
      FROM    PO_BOL B
              INNER JOIN PO_HEADER PH ON PH.PO_NO = B.BOOKING_NO
              INNER JOIN PO_INVOICE_HEADER H ON H.BOL_NO = B.BOL_NO
              INNER JOIN PO_INVOICE_DETAIL D ON D.INV_NO = H.INV_NO
              LEFT JOIN  VENDOR V ON V.VENDOR_NO = H.VENDOR_NO
      WHERE   H.TYPE = 'FACTORY'
        AND   ISNULL(H.[STATUS], '') = 'Closed'
        AND   ISNULL(PH.FREE_SAMPLE, 0) = 0
        AND   B.EBWF_STAGE IN ('Importing', 'Receiving', 'AP Review', 'Complete')
        AND   ISNULL(B.SHIP_TO_COUNTRY, '') <> 'CHINA'
        AND   B.EXPORT_COMPANY = @ExportCompany
        AND   B.BILL_OF_LADING_DATE >= @From AND B.BILL_OF_LADING_DATE < DATEADD(DAY, 1, @To)
        AND   NOT EXISTS (SELECT 1 FROM C_PM_TaxRefund T WHERE T.BOL_NO = B.BOL_NO AND T.[Status] <> 0)
      ```
      最後一個條件只用在依區間查詢:只找還沒有退稅單(作廢的不算)的 BOL。已有草稿與部分已退的由第 11 步每天檢查,已退稅的不再碰;不排除的話,區間起點固定在補建的起點(§2.8「上線順序」),每天要把那以來全部 BOL 的發票重讀一次。`bolNo` 有值時(第 10 步重算、T7 確認入帳時補建)不加這個條件。
      PDER 列、數量小於等於 0 的列、金額加總、幣別判斷都放 Service 做,才能把被略過的原因列給使用者看。單價的 `CAST` 寫法要跟上面一樣,金額才會和匯進 AP 的那一份逐列相同(§2.4)。`IsWarehouse = 1` 的發票不算,改走第 4 步。`Ref_Exchange_Rate`、`Ref_Currency`、`FOREIGN_CURRENCY` 是判斷幣別用的(§2.4)。`VENDOR_NO`、`VENDOR_NAME`、`INVOICE_DATE` 不寫進快照(§2.2);`VENDOR_NO` 用來分工廠層(第 8 步),另外兩個只在這次處理中使用(例如組略過清單)。`SHIP_TO_COUNTRY` 那一條排除進倉 BOL(§2.4);DEV 上已經建出來的進倉 BOL 草稿,用 SQL 改成 `Status = 0`(CAPBARBELL(DEV);正式站還沒上線,不會有)。
   4. `TaxRefundRepository.GetTransferLines(bolNo 清單)`:轉艙的原進倉金額。照 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\查證_轉艙列取法_集合式查詢_正式站.sql` 步驟 1～4 的連結寫成一句集合式查詢(不用 cursor、不拆字串),起點由 `#Cap` 的 CAP# 改成傳入的 BOL_NO;回傳出口 BOL、原進倉 CAP#、原進倉工廠、原進倉工廠發票 `INV_NO`、品項、出貨數量、原進倉發票的換算後單價,另帶原進倉工廠發票的 `Ref_Exchange_Rate`、`Ref_Currency`、`ISNULL(FOREIGN_CURRENCY, 'USD')`(`Ref_Exchange_Rate` 換算單價與判斷幣別都要用,另外兩個是判斷幣別用的,§2.4)。換算後單價的寫法跟第 3 步一樣:`CAST(PID.UNIT_AMT * PIH.Ref_Exchange_Rate AS DECIMAL(16,8))`,`PIH`、`PID` 是原進倉工廠發票的表頭與明細(查證腳本步驟 3 的別名);腳本取的是原始單價 `PID.UNIT_AMT`、沒有乘匯率,本包要乘(§2.4)。金額在 Service 算:每列 `Math.Round(出貨數量 × 換算後單價, 2, MidpointRounding.AwayFromZero)`,再依原進倉工廠發票的 `INV_NO` 加總成那一列快照的 `InvoiceAmount`。寫進快照的只有原進倉工廠發票的 `INV_NO` 與算出來的金額;原進倉 CAP# 與原進倉工廠只在這次處理中使用,不存(§2.2)。腳本的診斷 2～4(一個包裝對到多張進倉 PO、一組 PO 加品項對到多種單價、找不到單價)在 Service 判斷,「多種單價」比的是換算後單價:有任一種 → 這張 BOL 略過「轉艙金額取不到或不唯一」,不要猜。同一張原進倉 PO 加同一個品項對到多張原進倉工廠發票時:原進倉 CAP# 與換算後單價都相同 → 取發票號最小的那一張寫進快照;有任一個不同 → 照上面略過。
   5. `TaxRefundRepository.GetTaxRates(品項清單, blDate)`:照 §2.4 取每個品項的退稅率與增值稅率;各自取哪一天的值、參數值怎麼換算、查不到回 NULL,都照 §2.4。寫法照工作包 D T4 取退稅率的那一段(`OUTER APPLY (SELECT TOP 1 …)`;同一品項同一天有兩筆生效的 `TaxRate` 時取 `StartDate` 最晚的一筆)。
   6. 出口起算付款日:直接注入 master 上的 `ExportPaymentDateService`。不要自己另寫一份。
   7. `TaxRefundService.CreateByBillOfLadingDateRange(exportCompany, from, to)`:回傳 `TaxRefundCreateResultModel`(建立幾張、略過清單含 BOL_NO 與原因)。逐張 BOL 呼叫第 8 步。排程(T11)與 PG 人工指定區間都呼叫這一支,走同一套規則;區間只決定查哪些 B/L Date 的 BOL。
   8. `TaxRefundService.CreateOne(bolNo, 讀好的發票資料, conn, trans)`:一張 BOL 的建單,T7 確認入帳時替還沒有退稅單的 BOL 補建也呼叫它。
      - 依 §2.4 算出每張發票的金額並篩出納入的發票;轉艙的部分照第 4 步換成原進倉工廠的發票;一張都沒有 → 略過「沒有可納入的工廠發票」。
      - 納入的發票(含轉艙換進來的原進倉工廠發票)用第 2 步的 `ResolveCurrency` 判斷幣別:回傳「不一致」(兩種以上幣別)→ 略過「發票幣別不一致」。回傳一個幣別 → 那個幣別就是這張退稅單的 `Currency`;不管是哪一種幣別都照樣建單。
      - 取不到增值稅率、任一個品項取不到退稅率、查不到付款條件 → 都照樣建單,算不出來的欄位存 NULL(§2.4),不列進略過清單。
      - 已有沒作廢的退稅單(第 3 步的查詢已排除,例如兩次呼叫同時跑才會遇到)→ 不新增、不重算,也不列進略過清單。已退稅(400)的單不比對發票清單與金額:發票已拿去向稅局申請,不會再改;要調整走 CR-FACTORY、DR-FACTORY,本來就不納入退稅。
      - 都沒有問題 → 新增退稅單(狀態 100,`Currency` 存上面判出來的幣別)、每張發票一列快照,並依納入發票的 `VENDOR_NO` 分組(轉艙列用原進倉工廠),每家工廠新增一列工廠層(`Status` 1,金額與日期照 §2.4 加總、取最晚),算法照 §2.4。T7 確認入帳時替沒有退稅單的 BOL 補建也走這裡,工廠清單從這張 BOL 的工廠發票取。發票快照只寫 §2.2 列的欄位:`INV_NO`(轉艙列是原進倉工廠發票的發票號)、`SourceType`、金額、退稅率、付款天數與日期;工廠、發票日、原進倉 CAP# 不寫。快照的 `Status` 寫 1(納入)。一張 BOL 一個交易(§2.10)。
   9. 私有方法 `Calculate(refund, invoices, rates)`:只做 §2.4 的運算,建單與重算共用。先算每張發票,再算每家工廠的工廠層,最後由工廠層加總到退稅單。工廠層與退稅單的 `TaxRate`:納入品項只有一種退稅率時存那個值,否則 NULL;發票快照的 `TaxRate` 同樣規則。
   10. `TaxRefundService.Recalculate(refundUID)`:只限狀態 100 與部分已退(300)。部分已退的單只重算還沒入帳的工廠:已入帳工廠名下的快照與工廠層不動,事後多出來屬於已入帳工廠的發票不納入;重算後退稅單的合計由工廠層重新加總,狀態照 §2.3 重定。新出現的工廠加一列工廠層;還沒入帳的工廠重算後一張納入的發票都沒有了(例如發票不再是 `Closed`、被刪),那一列工廠層不刪、`Status` 改 −1,應退稅額當 0;之後又有納入的發票就改回 1。重讀這張 BOL 目前的工廠發票與退稅率(第 3～5 步帶這張 BOL),每張發票照目前的條件重新判斷:符合 §2.4 的是 1(新出現的加進快照;之前是 −1、現在符合的改回 1),不符合的是 −1。−1 只代表目前不符合條件。金額、退稅率、付款天數、出口起算付款日重算;之前因為資料不全存 NULL 的欄位,這時取得到就補上(§2.4)。幣別也重新判斷(呼叫第 2 步的 `ResolveCurrency`):納入的發票仍是同一種 → `Currency` 更新成判出來的幣別;變成兩種以上 → 回失敗訊息「發票幣別不一致」,這張單不動。
   11. `TaxRefundService.CheckDrafts(exportCompany)`:排程每天呼叫(T11)。逐張檢查這家出口公司全部狀態 100 與 300 的單,不看 B/L Date:
      - 300 的單 BOL 已取消 → 不作廢,比照已退稅:已入帳的工廠不動,還沒入帳的工廠照第 10 步重算(發票已被刪,這些工廠會變成 `Status = −1`);回傳另列這種 BOL,排程寫進 log(T11)。
      - 100 的單 BOL 已取消(`PO_BOL.EBWF_STAGE = 'Canceled'`)→ 作廢:`Status` 改 0、`Remark` 寫 `BOL Canceled`、`ModifiedBy` 是呼叫的帳號(排程專用帳號)。BOL 取消時 PBSC 會刪掉這張 BOL 的發票與貨櫃,`BOL_NO` 不變〔查證〕(`D:\Source Code\WEB\AspDevSite\Menu\B\BQ\BOL.Invoice.Inbound\BOL\PO_BOLsave.asp`,`EBWF_action = "Cancel"` 時呼叫 `DeleteInvoice`、`DeleteContainer`),所以這張 BOL 不會再被建單。
      - 其他(含 BOL 被退回 Processing)→ 呼叫第 10 步 `Recalculate`,不作廢。
      - 一張一個交易;某一張失敗(例如重算回「發票幣別不一致」)記進失敗清單,繼續下一張。凍結照 §2.7(歸屬日 NULL)。
      - 回傳作廢幾張、重算幾張、失敗清單(BOL_NO 與原因)、BOL 已取消的部分已退清單(BOL_NO)。
   12. Controller 加三支:`POST TaxRefund/CreateByBLDate`、`POST TaxRefund/Recalculate`、`POST TaxRefund/CheckDrafts`(名稱由 Will 決定)。`Recalculate` 只給 PG 用,畫面沒有重算按鈕。`CreateByBLDate` 收出口公司與 B/L Date 起訖兩個參數,排程與 PG 人工指定區間都用它;PG 怎麼呼叫(Swagger 或腳本)由 Will 決定。
5. **不要做的事**:
   - 四捨五入不要用 `Math.Round(x, 2)` 的預設:那是銀行家捨入(五取偶),跟 Excel 的 ROUND 不同。
   - 算不出付款日時不要用 0 天或 B/L Date + 3 + 90 帶過;存 NULL,讓使用者看得到警示。
   - 取不到退稅率或增值稅率時,不要用 0、13% 或其他預設值帶過,也不要因此不建單:照樣建單,應退稅額存 NULL(§2.4)。
   - 不做手動排除、恢復發票:哪些發票納入只看 §2.4 的條件,由建單與重算判斷。
   - 重算部分已退的單時,不要動已入帳工廠的快照與工廠層:那些金額已經向稅局申報並入帳(§2.3)。
   - 重算後沒有納入發票的工廠層不要刪:標 `Status = −1`,跟發票快照的做法一致。
   - 不要另外寫死 13% 或 1.13;退稅率與分母一律照 §2.4 從系統取,現行文中退稅 SP 寫死 1.13 的做法不沿用。
   - 不同幣別不要自動換算:發票是什麼幣別,退稅單就存什麼幣別;同一張 BOL 有兩種幣別就略過,不要換算成同一種再加總。
   - 不要把 `RMB` 寫死在程式裡當判斷條件或預設值,也不要因為幣別不是人民幣就不建單:日後有別的國家的供應商時,程式不用改就能建單。
   - 不要自己另寫一份出口起算付款日的算法;C、E 兩邊的 Z 要是同一個數字,只能用共用類別(分工總表 §2.11)。
   - 不要讀 AP 的 Payable 金額來「對齊」;本包只用 PBSC 的工廠發票(架構調整結論 §1 第 6 條)。
   - 不要呼叫 `CAP_GET_WEN_DATA_BY_EXPORT_TAX_RETURN_TJDC_SP_BY_WMS` 取轉艙金額:它逐筆跑,每個 CAP# 約 5～11 秒,而且同一張原進倉 PO 供貨給兩張出貨單時會少算(§2.8)。
   - 不納入 CR-FACTORY、DR-FACTORY 發票(§2.8)。
   - 轉艙的單價不要直接用原進倉發票的 `UNIT_AMT`:要跟一般發票一樣,先乘原進倉工廠發票的 `Ref_Exchange_Rate`(§2.4)。查證腳本沒有乘,照抄腳本的寫法會漏掉。
   - 不要為了測幣別去改 DEV 的 `PO_INVOICE_HEADER` 或其他 PBSC 既有的表:那些資料別的功能、別人的測試也在讀。幣別的判斷用假資料的單元測試測(怎麼測第 12 步)。
6. **怎麼測**:
   1. DEV CAPBARBELL 先放一筆底色參數:NBCP-E、Currency RMB、EffectiveFrom 2020-01-01、DiffTolerance 7、DelayDays 0(之後改用 T3 的參數視窗)。
   2. 用 Swagger 或 Postman 呼叫 `POST TaxRefund/CreateByBLDate`(出口公司 NBCP-E、2024-01-01～2024-01-31)→ 回傳建立張數與略過清單。DEV 的 2024-01 只有 1 張 NBCP-E BOL 有工廠發票,2025-12 有 14 張〔查證 2026-11-23〕;一張不夠測,改用 2025-12 或其他張數夠的月份,以下步驟、T3 的測試與 §6 第 2 條的日期都跟著換成實際用的月份。
   3. 核對:
      ```sql
      -- CAPBARBELL(DEV)
      SELECT T.BOL_NO, B.EXPORT_REFERENCE, T.FactoryAmount, T.TaxRate, T.TaxDivisor, T.RefundAmountExpected,
             T.PaymentTermDays, T.PaymentDueDate, T.ExpectedRefundDate, T.Status
      FROM   C_PM_TaxRefund T JOIN PO_BOL B ON B.BOL_NO = T.BOL_NO
      WHERE  B.BILL_OF_LADING_DATE >= '2024-01-01' AND B.BILL_OF_LADING_DATE < '2024-02-01' AND T.Status <> 0;

      -- 退稅單的應退稅額要等於各張發票加總(應為 0 列)
      SELECT T.UID, T.RefundAmountExpected, SUM(TI.RefundAmount) AS SumInvoice
      FROM   C_PM_TaxRefund T JOIN C_PM_TaxRefund_Invoice TI ON TI.TaxRefundUID = T.UID AND TI.Status <> -1
      WHERE  T.Status <> 0
      GROUP BY T.UID, T.RefundAmountExpected HAVING T.RefundAmountExpected <> SUM(TI.RefundAmount);

      -- 非轉艙的快照發票金額要等於用發票明細重算的結果(應為 0 列)
      SELECT TI.INV_NO, TI.InvoiceAmount, X.Amt
      FROM   C_PM_TaxRefund_Invoice TI
             JOIN (SELECT D.INV_NO, SUM(ROUND(D.QUANTITY * CAST(D.UNIT_AMT * H.Ref_Exchange_Rate AS DECIMAL(16,8)), 2)) AS Amt
                   FROM PO_INVOICE_DETAIL D JOIN PO_INVOICE_HEADER H ON H.INV_NO = D.INV_NO
                   WHERE D.DESCRIPTION <> 'PDER' AND D.QUANTITY > 0
                   GROUP BY D.INV_NO) X ON X.INV_NO = TI.INV_NO
      WHERE  TI.SourceType = 0 AND TI.InvoiceAmount <> X.Amt;
      ```
   4. 挑 CAP# CA36-011(Excel `D:\Claude Cowork\BQL\Payment Mgmt\From Sarah\2024_NBCP EXPOR_NEW 20240717(大胖子表).xlsx` JAN 分頁第 10～14 列,五家工廠)比 R、S、T、Z:Y 欄沒手調的列要分毫不差。DEV 沒有 CA36-011〔查證 2026-11-23〕:改從第 2 步實際用的月份挑 CAP#,把要比的 CAP# 清單交給 Steve,由他決定怎麼取得比對資料。
   5. 退稅率:在 DEV 的 `TaxRate` 找一個有品項退稅率、且不是 `Default4ERAD` 的品項,挑一張含這個品項的 BOL 建單 → 那張發票的 `TaxRate` 等於品項退稅率;和其他品項混在同一張發票時,發票與退稅單的 `TaxRate` 是 NULL,應退稅額照分組算。DEV 找不到這種品項時,在完成回報裡寫明這條沒測到。
   6. 轉艙:挑一張出口 BOL 的工廠發票是倉庫(`VENDOR.BelongsToLoc` 有值)的,建單 → 快照沒有倉庫那張,改成 `SourceType 1` 的原進倉發票列;用下面的 SQL 以 `INV_NO` 串回去,每一列都取得到原進倉工廠與原進倉 CAP#(不是這張出口 BOL 自己的 CAP#):
      ```sql
      -- CAPBARBELL(DEV)
      SELECT TI.INV_NO, TI.InvoiceAmount, H.VENDOR_NO AS InVendor, H.INVOICE_DATE, H.Ref_Exchange_Rate, OB.EXPORT_REFERENCE AS InCapNo
      FROM   C_PM_TaxRefund T
             JOIN C_PM_TaxRefund_Invoice TI ON TI.TaxRefundUID = T.UID AND TI.SourceType = 1
             JOIN PO_INVOICE_HEADER H ON H.INV_NO = TI.INV_NO
             JOIN PO_BOL OB ON OB.BOL_NO = H.BOL_NO
      WHERE  T.BOL_NO = '<出口 BOL_NO>' AND T.Status <> 0;
      ```
      把金額依 `InCapNo`、`InVendor` 加總後,與 `查證_轉艙列取法_集合式查詢_正式站.sql` 在 DEV 對同一個 CAP# 跑出的 `SysAmt` 比(DEV 跑這支腳本時,把 `#Excel` 換成這個 CAP#)。腳本用原始單價、沒有乘匯率(§2.4),所以先看上面 SQL 的 `Ref_Exchange_Rate`:
      - 這幾張原進倉工廠發票的匯率都是 1 → 兩邊的金額相同。
      - 有不是 1 的 → 把腳本步驟 3 的 `PID.UNIT_AMT` 改成 `CAST(PID.UNIT_AMT * PIH.Ref_Exchange_Rate AS DECIMAL(16,8)) AS UNIT_AMT` 再跑一次,用這次的 `SysAmt` 比 → 相同;快照的金額不等於「出貨數量 × 原始單價」。DEV 找不到匯率不是 1 的原進倉工廠發票時,在完成回報裡寫明這一項沒測到。
      - 腳本是整組加總後才取到小數 2 位,本包是逐列四捨五入再加總(§2.4);換算後單價的小數超過 2 位時,兩邊可能差幾分錢。有這種差異時,在完成回報裡列出 CAP# 與兩邊的金額。

      DEV 沒有轉艙資料時,在完成回報裡寫明。
   7. 再跑一次同區間 → 建立張數 0,沒有新增重複單:已有退稅單的 BOL 在第 3 步的查詢就排除了;草稿不在這一步重算(第 14 步)。
   8. 不該建單的情況:BOL 底下只有海運費等非工廠發票、工廠發票狀態不是 `Closed`、BOL 階段不在四種之內、免費樣品訂單(`PO_HEADER.FREE_SAMPLE = 1`)→ 都不產生退稅單,也不算進金額。只有 PDER 列的發票 → 金額 0,不納入。
   9. 資料不全照樣建單(§2.4):找一張查不到付款條件的發票 → 那張 BOL 有退稅單,`PaymentDueDate`、`ExpectedRefundDate` 是 NULL,其他欄位照常有值,不在略過清單。取不到退稅率、取不到增值稅率這兩種:DEV 有資料就實際建單看(有退稅單、`RefundAmountExpected` 是 NULL、不在略過清單);沒有資料就用單元測試、假資料測計算的部分,不改 DEV 的 `SystemParameter`、`TaxRate`。沒測到的在完成回報寫明。
   10. 狀態 400 的單呼叫 `POST TaxRefund/Recalculate` → 回失敗訊息,資料不變。
   11. 不帶 `token` 或用唯讀 token 呼叫這三支 → 401。
   12. 幣別:
       - 第 3 步第一段 SQL 加上 `T.Currency` → 建出來的單都是 `RMB`(DEV 現有的工廠發票判出來都是人民幣時)。
       - 判斷幣別與略過的邏輯用單元測試測,資料是測試程式裡自己寫的假資料,不改 DEV 的 `PO_INVOICE_HEADER`。直接呼叫第 4 點第 2 步的 `TaxRefundCurrencyHelper.ResolveCurrency`,至少測下表各組(一組是同一張 BOL 的納入發票;括號內依序是 `Ref_Exchange_Rate`、`Ref_Currency`、`FOREIGN_CURRENCY`),全部通過:

         | 假資料 | 預期結果 | 測的是什麼 |
         |---|---|---|
         | (1, USD, RMB)、(1, USD, RMB) | `RMB` | 匯率等於 1 看 `FOREIGN_CURRENCY`,不看 `Ref_Currency`;正式站現有資料就是這種 |
         | (1, USD, RMB)、(1, USD, USD) | 不一致 | 同一張 BOL 兩種幣別 → `CreateOne` 略過「發票幣別不一致」 |
         | (1, USD, USD)、(1, USD, USD) | `USD` | 整張 BOL 都是另一種幣別 → 判得出幣別,照樣建單,`Currency` 存 `USD` |
         | (7.1, USD, RMB) | `USD` | 匯率不等於 1 看 `Ref_Currency` |
         | (1, RMB, NULL) | `USD` | `FOREIGN_CURRENCY` 是 NULL 時當 `USD` |
         | (1, USD, RMB)、(7.1, RMB, USD) | `RMB` | 一張看 `FOREIGN_CURRENCY`、一張看 `Ref_Currency`,判出來相同就是一致 |
         | (1, USD, RMB)、(7.1, USD, RMB) | 不一致 | 兩張的三個值只差匯率,判出來是 `RMB` 與 `USD` |

       - 程式沒有寫死人民幣:在本包新增的後端程式(§2.10 表列的 `TaxRefund` 相關檔)裡搜尋字串 `RMB`,註解不算 → T2 完成時 0 筆(T6 完成後只會出現在兩個讀檔類別的 `Currency`,T6 第 4 點第 5 步)。
       - 測試程式放在哪裡、怎麼執行,在完成回報說明(第 4 點第 2 步)。
   13. 重算照目前條件重判:用 SQL 暫時把一張草稿某張快照發票的 `Status` 改成 −1(CAPBARBELL(DEV))→ Recalculate → 那張發票仍符合 §2.4,`Status` 回到 1,金額把它算進去。本包沒有 `ExcludeInvoice` 端點。
   14. 每天檢查草稿,呼叫 `POST TaxRefund/CheckDrafts`(NBCP-E)。BOL 取消與退回 Processing 兩種情況,用 SQL 在 `C_PM_TaxRefund` 新增測試草稿來測(`BOL_NO` 填 DEV 一張已取消、一張在 Processing 的 NBCP-E BOL,`Status` 100;CAPBARBELL(DEV)),不改 `PO_BOL`:
       - 一般草稿 → 重算,`ModifiedOn` 更新。
       - 已取消 BOL 的草稿 → `Status` 0、`Remark` 是 `BOL Canceled`、`ModifiedBy` 是呼叫的帳號。
       - Processing BOL 的草稿 → 仍是 100,被重算(發票都不符合 §2.4 時快照都是 −1,照常留著)。
       - 400 的單 → 不變。
       ```sql
       -- CAPBARBELL(DEV)
       SELECT T.BOL_NO, B.EBWF_STAGE, T.Status, T.Remark, T.ModifiedBy, T.ModifiedOn
       FROM   C_PM_TaxRefund T JOIN PO_BOL B ON B.BOL_NO = T.BOL_NO
       WHERE  T.ExportCompany = 'NBCP-E' AND T.ModifiedOn >= CAST(GETDATE() AS date)
       ORDER BY T.Status, T.BOL_NO;
       ```
       DEV 找不到已取消或 Processing 的 NBCP-E BOL 時,換別家出口公司;都沒有就在完成回報寫明。測完把新增的測試草稿改成 `Status = 0`。
   15. 工廠層:第 2 步建出來的單,工廠層列數 = 納入發票的不重複工廠數(轉艙算原進倉工廠),工廠層應退稅額加總 = 退稅單應退稅額(都應為 0 列):
       ```sql
       -- CAPBARBELL(DEV)
       SELECT T.UID, COUNT(F.UID) AS FactoryRows, X.Vendors
       FROM   C_PM_TaxRefund T
              LEFT JOIN C_PM_TaxRefund_Factory F ON F.TaxRefundUID = T.UID AND F.Status = 1
              CROSS APPLY (SELECT COUNT(DISTINCT H.VENDOR_NO) AS Vendors
                           FROM   C_PM_TaxRefund_Invoice TI JOIN PO_INVOICE_HEADER H ON H.INV_NO = TI.INV_NO
                           WHERE  TI.TaxRefundUID = T.UID AND TI.Status = 1) X
       WHERE  T.Status <> 0
       GROUP BY T.UID, X.Vendors HAVING COUNT(F.UID) <> X.Vendors;

       SELECT T.UID, T.RefundAmountExpected, SUM(F.RefundAmountExpected) AS SumFactory
       FROM   C_PM_TaxRefund T JOIN C_PM_TaxRefund_Factory F ON F.TaxRefundUID = T.UID AND F.Status = 1
       WHERE  T.Status <> 0
       GROUP BY T.UID, T.RefundAmountExpected HAVING T.RefundAmountExpected <> SUM(F.RefundAmountExpected);
       ```
   16. 進倉 BOL:DEV 找一張 `SHIP_TO_COUNTRY = 'CHINA'`、有可納入工廠發票的 BOL,用它的 B/L Date 區間呼叫 `CreateByBLDate` → 那張 BOL 沒有退稅單。DEV 找不到時在完成回報寫明。
   17. 部分已退的重算(T7 完成後補測):挑一張 300 的單,用 SQL 暫時把一家還沒入帳工廠名下某張快照發票的 `Status` 改成 −1、已入帳工廠名下某張也改成 −1(CAPBARBELL(DEV))→ 呼叫 `POST TaxRefund/Recalculate` → 沒入帳那家的發票回到 1、金額重算;已入帳那家的快照與工廠層都不動(仍是 −1、金額不變),退稅單的合計是工廠層重新加總的結果。測完把已入帳那家的快照改回 1。
7. **背景**:幣別依發票、不寫死人民幣,是 Steve 定的做法:日後有不同國家的供應商時才不會卡住;現有資料的幣別寫法已在正式站查過(§2.4)。幣別的判斷用假資料的單元測試測、不改 DEV 的 `PO_INVOICE_HEADER`,轉艙的單價跟一般發票一樣乘匯率,也是 Steve 定的做法。Excel 的 R、S、T、Z 欄定義與手調情況在 Phase 5 文件 §二-1。改用 PBSC 工廠發票、算法照發票匯入程式,是架構調整結論 §2「E」;同一節記了本包金額與 AP 的 Payable 可能不同的三種情況。退稅率照 G 的取法(待確認 CheckList 第 52 項)、轉艙依原進倉工廠金額(第 42、25 項)、排除免費樣品(第 62 項)都是 Steve 定案的做法。C 包報表的 Y 欄取 AP 的 Payable(分工總表 §2.8),與本包的 `FactoryAmount` 不是同一個來源。資料不全照樣建單並提醒、不做手動排除、轉艙同一品項對到多張發票時取發票號最小的一張、增值稅率與預設退稅率照合同 SP 的取法,是 Steve 對 Will 完成 T1、T2 後提問的決定。建單只找還沒有退稅單的 BOL、保留 `CreateByBLDate` 讓 PG 指定區間、已退稅的單直接跳過、BOL 取消時作廢草稿、每天檢查全部草稿,是 Steve 把建單改成排程(T11)時定的做法。工廠層、進倉 BOL 不建單、部分已退的 BOL 被取消時不作廢、重算後沒有納入發票的工廠保留並標 −1,都是 Steve 把實際退稅改成 BOL × 工廠時定的做法;標 −1 跟發票快照的做法一致。

### T3 退稅前端與入口、查詢頁框架與 BOL 清單視窗(查詢頁第三層)

1. **要做什麼**:建退稅的前端專案與 PBSC 入口頁,做查詢頁的框架(查詢列、工具列)與第三層「BOL 清單視窗」(含每張 BOL 展開的工廠表),提供底色參數、申報表格式設定、廠商稅籍查詢。
2. **改完使用者看到什麼**:
   - PBSC 選單 C → C.Accounting 底下(和 AR、AP、AP Report 同一層)多一個 Tax Refund,點了開新分頁進退稅頁。
   - 退稅頁只有一頁,沒有頁籤。欄名照互動雛型用中文,金額欄標幣別;本文的欄名清單把它寫成「應退稅額(幣別)」,括號裡顯示什麼照下一條。
   - 金額欄的幣別(共通規則,T4、T6、T7、T8、T10 的畫面都照這一條,各 Todo 不再重寫):
     - 括號裡的幣別不寫死,依查詢結果的幣別顯示:人民幣(`RMB`)顯示 ¥,其他幣別顯示幣別代碼(例如 `USD`)。
     - 幣別的來源:退稅單的畫面(BOL 清單視窗、退稅單明細、補款視窗、查詢頁第一、二層)用退稅單的 `Currency`;上傳申報表的視窗(T6、T7)用申報表格式對應的幣別(§2.5)。幣別由 API 回應帶出,前端只負責顯示,不自己判斷。
     - 同一個表格的資料有兩種以上幣別時:欄名不標幣別,改在每一列標幣別;不同幣別的金額不相加,小計與合計一種幣別一組。只有一種幣別時,小計與合計就只有一組。
     - 目前三家出口公司的退稅單都是人民幣,所以畫面上都是 ¥、合計一組。互動雛型畫面上的 ¥ 就是人民幣的顯示,雛型不用改。
   - 查詢列:Company 下拉(必選、沒有 All;選項顯示 `NBZH ( CAP-NB )`、`TJZHJ ( CAP-TJ )`、`TJZYJ ( CAP-TJZYJ )`,查詢時送出對應的出口公司代碼,§2.8)、年度起訖兩個選年的下拉(預設今年;起年大於迄年時自動對調)、GO。沒選 Company 就按 GO 會提示「請先選擇 Company」。查詢條件只有這幾個,沒有批次號、狀態。年度指會計年(§2.1 出口月份)。
   - 工具列:Upload 申報表(可多選)(T6、T7)、Tax Refund Setting(三個區塊。底色參數:列出這家公司各筆參數的幣別、生效日、差異容許值、延遲天數,一種幣別有自己的一組;按「新增」跳出視窗填幣別、生效日、容許值、延遲天數,儲存或取消,同一家公司同一種幣別同一個生效日已經有一筆時不能新增、顯示失敗訊息;既有那筆可以改容許值與延遲天數,幣別與生效日不能改。申報表格式:列出這家公司的申報表格式(寧波稅務局或天津稅務局)與生效日;按「新增」跳出視窗,儲存或取消,這個按鈕只有 `Tax Refund Manager` 看得到,因為選錯格式會讓這家公司的申報表全部上傳失敗;既有的不能改,要換格式就新增一筆較晚生效的。廠商稅籍查詢:輸入 Vendor# 或稅籍號碼,列出 Vendor#、公司名稱、稅籍號碼與「開 Vendor IV」連結(`Module/Vendor/Vendor4TabInfo.aspx?vendorId=…`),只查不改)、Closing(T5)。日期欄位都用日期選擇器。
   - 查詢結果是第一、二層表格(T8)。點第一層的「出口報關數」或第二層的「BOL 數」,打開 BOL 清單視窗:
     - 標題寫出口公司與出口月份;從第二層打開的另外寫申報年月與申報批次。
     - 上方小計:BOL 張數(另列草稿、部分已退、已退稅各幾張)、應退稅額、已退稅額、差異(標明只算已入帳的工廠)。
     - 欄位:▸(展開)、CAP#、B/L Date、發票張數(納入的工廠發票張數)、工廠貨款(幣別)、退稅率、應退稅額(幣別)、預計退稅日、最後申報年月、最後申報批次、最後申報日、最後實際退稅日、實際退稅額(幣別)、補款(幣別)、差異(幣別)。「最後…」四欄各取這張 BOL 已入帳工廠的最大值;入帳了兩批以上時,後兩欄另標「共 N 批」,滑過列出各批。沒有狀態欄;還沒有工廠入帳的單,申報與入帳欄位空白。退稅率是 NULL 的顯示「多種」;應退稅額也是 NULL 時(取不到退稅率或增值稅率,§2.4)不顯示「多種」,退稅率留空白。「補款(幣別)」這一欄先留空白,內容與點了開補款視窗的動作在 T10 做。從第一、二層打開的視窗只會有一種幣別(T8 帶入該列的幣別),上方小計只有一組。
     - 按 ▸ 展開這張 BOL 的工廠表,一家工廠一列(工廠層 `Status = 1` 的):工廠、工廠發票(訂單)張數、工廠貨款、退稅率、應退稅額、預計退稅日、申報年月、申報批次、申報日、實際退稅日、實際退稅額、其中補款、差異、申報表(已入帳的工廠有「明細」連結,點了展開這家工廠在那一批的申報表逐列資料,欄位與順序同 T6 的明細)。這張 BOL 有掛在 BOL 的補款時,最後加一列「補款(掛在 BOL:超過各工廠差額的部分)」。點 CAP# 開退稅單明細(T4)。
     - 視窗沒有重算按鈕,也沒有勾選框;重算由排程每天做(T2、T11)。沒有作廢退稅單的按鈕(BOL 取消時由排程作廢,T11)。
   - 底色照 §2.9:延遲的整列上色;入帳晚了的實際退稅日、超過容許值的差異各自那一格上色;預計退稅日、應退稅額算不出來的那一格顯示警示色(§2.9 第 4 條)。容許值與延遲天數依每一列退稅單的出口公司與幣別取;那個幣別還沒設定參數時,那些列不上底色,畫面上方提示「尚未設定退稅參數」並帶出幣別(§2.9)。
3. **資料範例**:無新的資料變化;畫面資料來自 T2。
4. **要改的地方**:
   1. 前提:T1、T2 完成;退稅前端的 repo 與測試站台網址已備妥(由 Will 自行處理,§3)。
   2. 後端 `TaxRefundRepository.GetList(parameters)`:條件 `ExportCompany`、B/L Date 起訖(兩個都必帶,沒帶就回傳空清單)、`BatchUID`(選填,從第二層打開時帶)、`Currency`(選填,從第一、二層打開時帶該列的幣別,T8);`Status <> 0`。`BatchUID` 有值時,條件是「有任一家工廠在這批」(`EXISTS` 工廠層 `BatchUID = @BatchUID`)。回傳的每一列帶退稅單的 `Currency`,前端用它顯示金額欄的幣別(第 2 點的共通規則)。`C_PM_TaxRefund` JOIN `PO_BOL`(取 `EXPORT_REFERENCE` 當 CAP#、`BILL_OF_LADING_DATE`)、子查詢算納入張數;最後申報年月、最後申報批次、最後申報日、最後實際退稅日、批次數從工廠層 JOIN `C_PM_TaxRefund_Batch` 取 `MAX`、`COUNT(DISTINCT BatchUID)`,另帶各批的申報年月與批次(「共 N 批」滑過用)與工廠層清單(展開用,含工廠名稱:以 `VENDOR_NO` 串 `VENDOR` 取、名下納入發票張數、各金額與日期)。補款相關的值在 T10 第 4 點第 8 步補上。條件類別放 `PBSC.CAP.WebApi.Repository\Parameters\`。出口月份換成 B/L Date 起訖由前端依第一層回傳的起訖日帶入(T8)。
   3. 後端 `TaxRefundRepository.GetBatchLinesByBOL(batchUID, bolNo, vendorNo)`:這張 BOL 這家工廠在這個批次的申報明細(工廠表「明細」展開用,`BatchLine` 的 `BOL_NO` 與 `VENDOR_NO`)。
   4. 後端 `TaxRefundService` 加底色參數維護(規則在 §2.9):
      - `GetParams(exportCompany)`:這家公司 `Status = 1` 的各筆參數,每一筆帶 `Currency`,依幣別、生效日排序。另帶新增時可選的幣別清單:這家公司沒作廢的退稅單用到的幣別(`C_PM_TaxRefund` 的 `Currency`,不重複),加上已有參數的幣別,去掉重複。
      - `GetCurrentParam(exportCompany, currency)`:出口公司與幣別都相同、`Status = 1`、`EffectiveFrom` ≤ 今天的最新一筆;沒有就回 NULL。本包取容許值與延遲天數都用這個條件(T6、T8、T10 引用這裡)。
      - `CreateParam(model)`:`model` 帶 `Currency`,必填。同公司同幣別同生效日已經有 `Status = 1` 的一筆就回失敗訊息;先查再寫,不要等資料庫的唯一索引丟例外。
      - `UpdateParam(paramUID, diffTolerance, delayDays)`:只改這兩個值。幣別與生效日不能改,要換就新增一筆。

      另加廠商稅籍查詢:`SearchVendorTax(keyword)`,查 `VENDOR` 的 `VENDOR_NO`、`VENDOR_COMPANY_NAME`、`CompanyTaxId`,`VENDOR_NO` 等於輸入值,或 `CompanyTaxId` 去空白後等於輸入值;只查不改。

      另加申報表格式設定:`GetDeclFormats(exportCompany)`(這家公司 `Status = 1` 的各筆)、`GetCurrentDeclFormat(exportCompany)`(`EffectiveFrom` ≤ 今天的最新一筆,沒有就回 NULL;T6 上傳時用它)、`CreateDeclFormat(model)`(格式代碼只接受 `NB`、`TJ`;同公司同生效日已存在就回失敗訊息;只有 `Tax Refund Manager` 能做)。`CreateDeclFormat` 的角色檢查用 T5 的 `TaxRefundCloseService.IsManager()`:T5 排在本 Todo 之後,所以新增端點的角色檢查在 T5 完成時補上,補上前不開放新增(端點先不建、畫面先不放「新增」按鈕),這段期間用 T1 寫入的初值測。
   5. Controller:`POST TaxRefund/List`、`POST TaxRefund/BatchLines`、`POST TaxRefund/Param/List`、`POST TaxRefund/Param/Create`、`POST TaxRefund/Param/Update`、`POST TaxRefund/DeclFormat/List`(回應除了清單,另帶今天生效的那一筆,T6 的上傳按鈕旁要顯示)、`POST TaxRefund/DeclFormat/Create`(後一支等 T5,見上一步)、`POST TaxRefund/VendorTax/Search`(名稱由 Will 決定)。`List` 的回應除了清單,另帶今天生效的參數與伺服器今天的日期:查詢結果有幾種幣別就帶幾組,一組是幣別、容許值、延遲天數,各用 `GetCurrentParam(exportCompany, 那個幣別)` 取;查不到參數的幣別不帶那一組。前端依每一列的 `Currency` 找對應的那一組算底色;找不到那一組的列不套 §2.9 第 1～3 條,並顯示「尚未設定退稅參數」的提示(§2.9)。`Param/List` 的回應是 `GetParams` 的參數清單與可選的幣別清單。
   6. 前端專案:照 §2.10 以樣本為底建新專案,只留共用的骨架(token、`config.json`、API 呼叫、CapMUI v1),排櫃的頁面不要帶過來。Company 下拉的選項來自 `GET TaxRefund/InitialOption`:顯示名稱,查詢時送出出口公司代碼。
   7. 前端查詢列、工具列、BOL 清單視窗:查詢列照樣本的 `ShipmentSummarySearchBar.tsx`;Tax Refund Setting 一個對話框,只呼叫 API、不在前端寫規則。新增資料一律「按鈕 → 跳出視窗 → 儲存/取消」,日期欄位用日期選擇器。Tax Refund Setting 的底色參數區塊,清單多一欄幣別,差異容許值照那一筆的幣別標示(用下面的共用函式);新增視窗的幣別用下拉,選項是 `Param/List` 回應帶的可選幣別清單,不讓使用者自己打字,因為幣別的寫法要跟退稅單的 `Currency` 完全相同才取得到。Tax Refund Setting 的申報表格式區塊,格式用下拉(寧波稅務局、天津稅務局),「新增」依 `InitialOption` 的 `IsManager`(T5)決定顯不顯示。廠商稅籍查詢區塊呼叫 `VendorTax/Search`,「開 Vendor IV」連結開新分頁到 PBSC 的 `Module/Vendor/Vendor4TabInfo.aspx?vendorId=…`。BOL 清單視窗的 ▸ 展開用 `List` 回傳的工廠層清單;「共 N 批」滑過列出各批。寫入按鈕照防重複提交規範(§2.10)。底色用表格的列樣式與欄位樣式做。金額欄的幣別照第 2 點的共通規則,寫成一個共用的函式(傳入幣別代碼,`RMB` 回傳 ¥、其他回傳代碼本身),本包所有畫面的欄名、小計與合計都用它,不要在各畫面的欄名裡各自寫 ¥。T8 完成前,BOL 清單視窗先用一個暫用的月份輸入打開來測,T8 完成後拿掉。
   8. PBSC 入口:新增 `D:\Source Code\WEB\ProductionPBSC\Module\React\TaxRefund\LinkTo.aspx(.cs)`,照 `Module\React\ContainerArrangement\LinkTo.aspx(.cs)` 寫,設定鍵改成 `PBSC.CAP.React.TaxRefund.MainPageUrl`;`Web.config` 的 appSettings 加這個鍵。SVN 這份 `Web.config` 是正式站的設定,第 307～316 行既有的入口鍵都是正式站網址〔查證 2026-11-23〕:值填正式站網址,還不知道就留空字串,列進完成回報的上線設定(§6 第 14 條)。DEV 測試時,在 DEV 的 PBSC 站台(位置見分工總表 §2.12)`Web.config` 另外加同一個鍵,值填退稅前端的測試站台網址(§3)。
   9. 選單:寫一支 SQL 腳本在 WebSiteMap 表加 Tax Refund 節點,顯示名稱 `Tax Refund`,掛在 C → C.Accounting 底下,指到上一步的 `LinkTo.aspx`,開放給 `Tax Refund User`、`Tax Refund Manager` 兩個角色:`WebSiteMapRole` 加兩列,`SiteMapUID` 是新節點的 `UID`、`RoleID` 是兩個角色在 `WebRole` 的 `RoleID`〔查證 2026-11-23:DEV 的欄位;兩個角色 DEV 還沒建,§3〕。寫之前先在 DEV 查 C.Accounting 底下現有的一列(例如 AP),照它的欄位值填。腳本開頭寫 `USE CAPBARBELL;` 與 `GO`。
5. **不要做的事**:
   - Company 不要提供 All;退稅由每家出口公司各自處理。
   - 查詢列不要加批次號、狀態篩選:使用者看進度是看出口月份與申報批次,要看某一批的 BOL 從第二層點進去。
   - 不要在前端判斷誰能做什麼;前端只隱藏按鈕,真正的檢查在後端(§2.10)。
   - 金額欄的欄名不要寫死 ¥,也不要把不同幣別的金額加在一起:幣別照第 2 點的共通規則,由 API 回傳的 `Currency` 決定。
   - 不要改樣本 repo `D:\git\ContainerArrangement-Frontend\` 本身;退稅是另一個專案。
   - 不改 PBSC 站台其他入口頁與既有的 `Web.config` 設定值,只新增自己的鍵。
   - 不做重算按鈕與勾選框:跟排程每天做的事一樣,放在畫面上會讓使用者以為要自己按。
   - 不做互動雛型上這些元素:第一層與 BOL 清單的狀態欄、「工廠/發票」欄、工廠訂單欄、工廠表的狀態欄、對照表來源欄;雛型視窗底部與頁面下方的灰字是設計說明,不用做,實作只做本包列的系統訊息。
   - 廠商稅籍查詢只查不改:稅籍號碼要改,到 Vendor IV 改。
6. **怎麼測**:
   1. 用 Swagger 或 Postman 呼叫 `POST TaxRefund/List`:不帶 `ExportCompany` → 空清單;帶 NBCP-E、B/L Date 起訖用 T2 怎麼測第 2 步實際用的月份 → 筆數等於 T2 第 6-3 步第一段 SQL 的筆數;帶 DJCP-E 看不到 NBCP-E 的單;唯讀 token → 401。
   2. 本機啟動前端(網址要帶 `?token=`,做法見樣本的 `CLAUDE.md`)→ 不選 Company 按 GO → 提示,不查詢。
   3. 年度選 2026 到 2025 → 自動對調成 2025～2026。
   4. 用暫用的月份輸入打開 BOL 清單視窗(NBCP-E、同第 1 步的月份)→ 筆數與第 1 步相同;沒有狀態欄;退稅率混合的單顯示「多種」;按 ▸ 展開 → 列數等於這張單工廠層 `Status = 1` 的列數,各工廠的應退稅額相加等於 BOL 列的應退稅額。
   5. 工具列沒有 Create。Company 下拉顯示三個名稱;選 `NBZH ( CAP-NB )` 按 GO,瀏覽器送出的 request 帶的是 NBCP-E。
   6. Tax Refund Setting:底色參數清單有幣別欄(T2 怎麼測第 1 步放的那一筆是 `RMB`);新增一筆(幣別選 `RMB`、生效日填明天)→ 清單出現;同一個幣別、同一個生效日再新增一次 → 失敗訊息,資料不變;改今天生效那一筆的容許值 → 底色立刻照新值。測完把明天生效的那一筆改成 `Status = 0`(CAPBARBELL(DEV))。申報表格式區塊:選 `NBZH ( CAP-NB )` 看到「寧波稅務局」與生效日,選 `TJZYJ ( CAP-TJZYJ )` 看到「天津稅務局」。T5 完成後補測:用有 `Tax Refund Manager` 的帳號新增一筆明天生效的 → 清單出現,今天上傳仍用舊格式;同一個生效日再新增 → 失敗訊息;用只有 `Tax Refund User` 的帳號看不到「新增」按鈕,以 Postman 直接呼叫 `DeclFormat/Create` → 失敗訊息,資料不變。測完把新增的那筆改成 `Status = 0`(CAPBARBELL(DEV))。
   7. 底色(§2.9),用 SQL 暫改測試單的日期與金額(CAPBARBELL(DEV)),測完改回;NBCP-E、`RMB` 那一筆參數的延遲天數設 0、容許值設 7:
      - 還沒入帳的工廠、工廠層預計退稅日 = 昨天 → BOL 整列延遲底色,展開表那家工廠那一列也是;預計退稅日 = 今天 → 沒有。
      - 已入帳的工廠、實際退稅日晚於這家工廠的預計退稅日 → BOL 列的最後實際退稅日那一格、展開表那家工廠的實際退稅日那一格有底色;整列沒有。
      - 差異 −7.01 → 差異格有底色;差異 7.00 → 沒有。
      - 預計退稅日 NULL → 那一格警示色,整列沒有延遲底色。
      - 應退稅額 NULL(用 SQL 暫時把一張草稿的 `RefundAmountExpected`、`TaxRate` 改成 NULL)→ 應退稅額那一格警示色,退稅率空白、不顯示「多種」。
      - 延遲天數改 3 → 預計退稅日是昨天的那列不再有延遲底色。
   8. BOL 清單視窗沒有 Recalculate 按鈕、沒有勾選框。
   9. 入口:用有 `Tax Refund User` 的帳號登入 DEV 的 PBSC → C → C.Accounting 看得到 Tax Refund,點了開新分頁進到退稅頁,不用再登入;沒有這兩個角色的帳號看不到這個選單;把網址的 token 改掉重新整理 → API 回 401,畫面顯示錯誤而不是空白清單。
   10. 不該變的:PBSC 選單的 Shipment Mgmt、C.Accounting 底下其他入口照常開啟。
   11. 金額欄的幣別:BOL 清單視窗的金額欄名都帶 ¥(DEV 的單都是 `RMB`)。用 SQL 暫時把這個月其中一張單的 `Currency` 改成 `USD`(CAPBARBELL(DEV))→ 重新打開視窗:欄名不標幣別,每一列各標 ¥ 或 USD,上方小計分成 ¥ 與 USD 兩組、沒有把兩種幣別加在一起。再把這個月的單全部改成 `USD` → 欄名變成「應退稅額(USD)」這種寫法,小計一組。測完全部改回 `RMB`。
   12. 底色參數依幣別取(§2.9):照第 7 步的做法準備一張差異是 −7.01 的測試單,再用 SQL 暫時把它的 `Currency` 改成 `USD`(CAPBARBELL(DEV);NBCP-E 這時還沒有 `USD` 的參數,`RMB` 那一筆的容許值是 7)→ 重新打開視窗:
       - `USD` 那一列的差異格沒有底色,畫面上方提示「尚未設定退稅參數:USD」;同一個視窗裡 `RMB` 的列照 `RMB` 那一筆參數上底色,不受影響。
       - Tax Refund Setting 新增一筆:幣別的下拉有 `USD`,選 `USD`、生效日填今天、容許值 8、延遲天數 0 → 清單多一筆 `USD`。重新打開視窗 → 提示消失,`USD` 那一列的差異格仍然沒有底色(7.01 沒有超過 `USD` 自己的 8;如果誤用 `RMB` 的 7 就會有底色)。
       - 把 `USD` 那一筆的容許值改成 1 → `USD` 那一列的差異格有底色。
       - 用 Postman 呼叫 `POST TaxRefund/List` → 回應帶兩組參數(`RMB`、`USD`)。
       - 測完把那張單的 `Currency` 與差異改回原值,`USD` 那一筆參數改成 `Status = 0`(CAPBARBELL(DEV))。
   13. 廠商稅籍查詢:輸入一個 DEV 有 `CompanyTaxId` 的 Vendor# → 列出那一家與稅籍號碼;輸入它的稅籍號碼 → 列出同一家;點「開 Vendor IV」→ 新分頁開到那一家的 Vendor IV。區塊沒有儲存或修改的按鈕。
   14. 多批與部分已退(T7 完成後補測):一張 BOL 兩家工廠分在兩批入帳 → BOL 列的最後申報批次是較晚那一批,後兩欄標「共 2 批」,滑過列出兩批;只入帳一家時,上方小計的部分已退張數多 1,展開表另一家的申報欄位空白;從第二層點其中一批打開 → 這張 BOL 有出現。展開表「明細」→ 只列那家工廠在那一批的申報列。
7. **背景**:金額欄的幣別依退稅單、不寫死 ¥,是 Steve 定的做法(幣別依發票,T2)。底色參數依出口公司與幣別各存一筆、取參數時帶幣別,也是 Steve 定的做法:容許值是金額,不同幣別不能共用同一個數字。查詢頁的樣子照 Steve 確認過的互動雛型 `D:\Claude Cowork\BQL\Payment Mgmt\docs\雛型-退稅入帳登錄.html`(查詢列只留 Company 與年度起訖、BOL 清單沒有狀態欄、批次分申報年月與申報批次兩欄)。底色是老闆指定的原則(Phase 5 文件 §2.7 R3、§五-2「底色規則」),會議紀錄在 `D:\Claude Cowork\BQL\Payment Mgmt\Recap.docx`。前端與 token 照 Shipment Mgmt 的做法,是架構調整結論 §1 第 1、2 條。選單位置與角色是 Steve 定的(待確認 CheckList 第 50 項)。BOL 清單的「最後…」欄、「共 N 批」、▸ 工廠展開表、拿掉重算按鈕、新增一律按鈕跳視窗、廠商稅籍查詢,照 Steve 逐項確認過的 BOL × 工廠雛型 `D:\Claude Cowork\BQL\Payment Mgmt\docs\雛型-退稅入帳登錄_BOLx工廠_草稿.html`;重算按鈕拿掉是因為跟排程做的事一樣,會讓使用者混淆。

### T4 退稅單明細頁與備查文件

1. **要做什麼**:做退稅單明細(退稅單欄位加工廠發票表格),讓使用者看這張 BOL 的工廠發票,並在 BOL 底下上傳備查文件。
2. **改完使用者看到什麼**:
   - 清單點一列 → 開明細,標題用 CAP#,例 `Tax Refund : CA36-011`。
   - 上方是退稅單欄位(唯讀,備註可改),含幣別(退稅單的 `Currency`);下方是工廠發票表格:Invoice #、Factory、Invoice Date、Amount、Refund Amount、Payment Term Days、Payment Due Date、狀態(納入/不符合條件)。表格唯讀。金額欄(上方的各金額、表格的 Amount、Refund Amount)的幣別照 T3 的共通規則,用這張退稅單的 `Currency`。Factory、Invoice Date 與轉艙列的原進倉 CAP# 不是快照的欄位,是用發票號即時查出來的(第 4 點第 2 步)。
   - 中間多一區「工廠退稅」,唯讀,一家工廠一列(工廠層 `Status = 1` 的):Factory、發票張數、應退稅額、申報年月、申報批次、申報日、實際退稅日、實際退稅額、差異。
   - 附件區可以上傳、瀏覽、下載出口報關文件與提單;附件掛在 BOL 底下。
3. **資料範例**(示意):退稅單 100、三張發票 `Status` 都是 1,表格的狀態都顯示納入。其中一張後來不再符合 §2.4(例如發票狀態不再是 `Closed`)→ 重算後那張 `Status` 變 −1、狀態顯示不符合條件,Factory Amount 與應退稅額只算剩下兩張,退稅單仍是 100。
4. **要改的地方**:
   1. 前提:T3 完成。
   2. 後端 `TaxRefundInvoiceRepository.GetByRefund(refundUID)`:快照表沒有工廠、發票日、原進倉 CAP#(§2.2),這裡每次查詢即時取:
      - 快照以 `C_PM_TaxRefund_Invoice.INV_NO = PO_INVOICE_HEADER.INV_NO` LEFT JOIN `PO_INVOICE_HEADER`,取工廠 `VENDOR_NO`、工廠名稱 `VENDOR_NAME`、發票日 `INVOICE_DATE`。`INV_NO` 是 `PO_INVOICE_HEADER` 的主鍵,一列快照只會串到一列,列數不會變多。
      - 再以那張發票的 `PO_INVOICE_HEADER.BOL_NO = PO_BOL.BOL_NO` LEFT JOIN `PO_BOL` 取 `EXPORT_REFERENCE`。`SourceType 1` 的列,這個值就是原進倉 CAP#,回傳給畫面;`SourceType 0` 的列串到的是這張出口 BOL 自己,不用回傳。
   3. 後端 `TaxRefundService.GetDetail(refundUID)`:退稅單欄位(含 `Currency`,另帶 CAP# 給標題用;撤回紀錄在退稅單)、工廠層清單(`Status = 1` 的列,工廠名稱以 `VENDOR_NO` 串 `VENDOR` 取,申報年月與批次以 `BatchUID` 串 `C_PM_TaxRefund_Batch` 取)加發票清單(含 `Status` −1 的列)。
   4. 後端 `TaxRefundService.UpdateRemark(refundUID, remark)`:作廢以外都可以;不檢查凍結。
   5. Controller:`POST TaxRefund/Detail`、`POST TaxRefund/UpdateRemark`。
   6. 前端明細:用對話框或另一個路由都可以,以樣本專案現有的明細呈現方式為準。發票表格唯讀;轉艙的發票列另顯示原進倉 CAP#;按鈕只有 Save Remark。
   7. 附件:怎麼做由 Will 決定(Steve 定案),本文只列要求與參考資訊。
      - 要求:退稅單可以上傳、瀏覽、下載兩類文件:出口報關文件、提單。附件掛在 BOL(`BOL_NO`)底下,不掛在退稅單 UID;檔案類型至少支援 PDF 與圖片。
      - 參考〔代理,除標明者外沒有逐行複核〕:PBSC Web API 不直接寫附件的表,而是呼叫 PBSC 站台的 SOAP 服務 `CAPAttachService.asmx`(Connected Service 在 `PBSC.CAP.WebApi\Connected Services\cap.pbsc.attachments\`;服務端是 `D:\Source Code\WEB\ProductionPBSC\App_Code\services\CAPAttachService.cs` 與 `D:\Source Code\WEB\ProductionPBSC\App_Code\Model\B\BQ\CustomPredecralationFileMgr.cs`,這三個位置存在已確認)。附件資料在 `CAPAttachment`(以 ApplicationType、DataType、SourceID 指到所屬資料)與 `CAPFiles`(實體檔),檔案存在 PBSC 網站主機的磁碟。下載與作廢是通用的;上傳是每種附件各寫一支,新增一種附件要 Web API 與 PBSC 站台兩邊都改。
      - 掛在 BOL_NO 底下的先例是中國海關預錄單〔查證〕:`PBSC.CAP.WebApi\Controllers\ChinaCustomController.cs` 第 146-155 行的 `UploadFile`、`PBSC.CAP.WebApi\Services\ChinaCustomService.cs` 第 426-449 行的 `UploadSingleFile`(以 `request.BOLNo` 與目前帳號呼叫 `UploadFileByWebService`)。
      - 做法定了以後,把會改到 PBSC 站台的哪些檔告訴 Steve(那些檔別的功能也在用)。
5. **不要做的事**:
   - 附件不要掛在退稅單 UID;掛 BOL,之後其他模組看同一票文件時不必經過退稅單。
   - 不做整包下載(§2.8 #10)。
   - 不做留言頁籤,先只用備註欄(§2.8)。
   - 不做排除、恢復發票的按鈕:發票納不納入由建單與重算依 §2.4 判斷(T2)。
   - 不要在快照表另存工廠、發票日、原進倉 CAP#:這三個值都能用 `INV_NO` 串 `PO_INVOICE_HEADER` 取得(§2.2),多存一份就多一處要同步。
6. **怎麼測**:
   1. 開一張草稿明細 → 標題是這張 BOL 的 CAP#;發票張數與清單的 Invoice Count 一致;每一列的 Factory、Invoice Date 與 `PO_INVOICE_HEADER` 同一個 `INV_NO` 的 `VENDOR_NAME`、`INVOICE_DATE` 相同。有轉艙列的單(T2 怎麼測第 6 步那一張)→ 轉艙列顯示的原進倉 CAP# 與 T2 怎麼測第 6 步 SQL 的 `InCapNo` 相同。「工廠退稅」區的列數與各工廠的應退稅額,和 BOL 清單視窗展開表相同。
   2. 明細沒有 Exclude、Include 按鈕。用 SQL 暫時把草稿某張快照發票的 `Status` 改成 −1(CAPBARBELL(DEV))→ 重開明細,那一列的狀態顯示不符合條件,Factory Amount 與應退稅額不變(還沒重算);用 Postman 呼叫 `POST TaxRefund/Recalculate` 重算這張單 → 那張發票仍符合 §2.4,`Status` 回到 1(T2 怎麼測第 13 步)。查詢:
      ```sql
      -- CAPBARBELL(DEV)
      SELECT T.Status, T.FactoryAmount, T.RefundAmountExpected, TI.INV_NO, TI.Status AS InvoiceStatus
      FROM   C_PM_TaxRefund T JOIN C_PM_TaxRefund_Invoice TI ON TI.TaxRefundUID = T.UID
      WHERE  T.UID = '<退稅單UID>';
      ```
   3. 備註寫中文存檔 → 重開明細仍是原本的中文(不是問號)。
   4. 附件上傳、瀏覽、單檔下載都正常;附件資料指向的是這張 BOL(`BOL_NO`),不是退稅單 UID。
   5. 不該變的:中國海關預錄單的檔案上傳、下載照常(如果附件做法改到了共用的服務)。
7. **背景**:工廠到票日期不在本包:到票日存在 AP 的工廠發票層(工作包 F),大胖子表 AA 欄由 C 讀 AP(待確認 CheckList 第 11 項,§2.8),所以明細不填、不顯示到票日,也沒有「發票到齊」的狀態。附件由 Will 自行處理,是架構調整結論 §2「E」。快照表不存工廠、發票日、原進倉 CAP#,改用發票號即時查,是 Steve 定的做法:能從別的資料取得的就不多存一份。

### T5 月結凍結:退稅關帳表、Service 檢查、關帳視窗

1. **要做什麼**:建退稅自己的關帳(`C_PM_Close`),所有會寫入的 Service 方法開頭依 §2.7 檢查凍結,被擋就回失敗訊息。
2. **改完使用者看到什麼**:查詢頁工具列多一顆 Closing(只有 `Tax Refund Manager` 看得到):顯示所選出口公司目前的退稅關帳日,可以設定更晚的關帳日。關帳後,任何申報日或入帳日落在關帳日當天或以前的動作,都會跳出「已關帳到 yyyy-MM-dd」的訊息。AP 的關帳與它無關。
3. **資料範例**(示意):`C_PM_Close` 有 NBCP-E 2026-10-31 → 申報日 2026-10-23 的批次不能再作廢,申報日或入帳日在 10 月的批次也不能再登錄;申報日、入帳日都在 11 月的可以。
4. **要改的地方**:
   1. 角色檢查:在 `TaxRefundCloseService` 寫一個公開方法 `IsManager()`,用 `IWebUserRoleService.GetUserRole()`(§2.10)取目前帳號的角色,比對設定 `TaxRefund:ManagerRole`(`appsettings.json`,值 `Tax Refund Manager`,不寫死在程式裡)。`GetUserRole()` 在使用者一個角色都沒有時回傳 null、帳號查不到時丟例外(`WebUserRoleService.cs` 第 46-69 行)〔查證〕,兩種情況都當成「沒有角色」。T9 的作廢批次也用它。T3 的 `CreateDeclFormat` 在這一步補上 `IsManager()` 檢查(沒有角色回失敗訊息),同時建 `POST TaxRefund/DeclFormat/Create` 端點、放上畫面的「新增」按鈕,並做 T3 怎麼測第 6 步的補測。`GET TaxRefund/InitialOption` 的回應加旗標 `IsManager`,前端依它顯示或隱藏 Closing、Void Batch 與申報表格式的「新增」按鈕。
   2. `TaxRefundCloseRepository`:`GetLatestClosingDate(exportCompany)`(這家出口公司最大的 `ClosingDate`,也就是 `MAX(ClosingDate)`;一列都沒有就回 NULL。`C_PM_Close` 沒有狀態欄,不用加狀態條件);`Create(entity)`。
   3. `TaxRefundCloseService.Create(exportCompany, closingDate)`:開頭檢查 `IsManager()`,沒有角色回失敗訊息;新的關帳日一定要晚於目前最新關帳日,否則回失敗訊息。
   4. `TaxRefundCloseService.CheckFrozen(exportCompany, DateTime? postDate)`:`postDate` 是 NULL 或公司沒有關帳紀錄 → 通過;`postDate <= 最新關帳日` → 不通過,訊息「已關帳到 {關帳日},不能異動 {postDate} 的資料」;其他 → 通過。用 `<=`,關帳日當天也擋。
   5. 在 T2、T4 已寫的方法(建單、`Recalculate`、`CheckDrafts`)開頭呼叫 `CheckFrozen`,歸屬日傳 NULL;之後 T7、T9 新寫的方法依 §2.7 傳日期;改備註不檢查(§2.7)。所有方法都走這一個檢查,日後歸屬日規則改了只改這裡。
   6. Controller:`POST TaxRefund/Close/Latest`、`POST TaxRefund/Close/Create`。
   7. 前端:工具列加 Closing 按鈕與對話框(顯示目前關帳日、日期欄、Save);依 `InitialOption` 的 `IsManager` 決定顯不顯示。
5. **不要做的事**:
   - 不要只在前端檢查凍結;要在 Service 檢查,直接打 API 繞過畫面也一樣被擋。
   - 不要讀寫 AP 的關帳資料;退稅自己結帳,也不連 AEP(架構調整結論 §2「E」)。
   - 不做反關帳、按期間鎖定(Phase 5 文件 §七「不在本期」)。所以 `C_PM_Close` 不設狀態欄,關帳列只新增,不改、不停用(§2.2)。會計月份對照表是 B 建給日後依會計月份查詢用的(分工總表 §2.10),本包的凍結不讀它。
6. **怎麼測**:
   1. 用有 `Tax Refund Manager` 的帳號:Closing 設 NBCP-E 2026-10-31 → 再設 2026-10-15 → 被拒。用只有 `Tax Refund User` 的帳號:看不到 Closing;以 Postman 直接呼叫 `Close/Create` → 失敗訊息,資料不變。
   2. 核對:
      ```sql
      -- CAPBARBELL(DEV)
      SELECT ExportCompany, ClosingDate, CreatedBy FROM C_PM_Close ORDER BY ExportCompany, ClosingDate;

      -- 各出口公司的最新關帳日
      SELECT ExportCompany, MAX(ClosingDate) AS LatestClosingDate FROM C_PM_Close GROUP BY ExportCompany;
      ```
      → 第一段 NBCP-E 只有 2026-10-31 一列;DJCP-E 沒有資料(別家不受影響)。第二段 NBCP-E 是 2026-10-31,與 Closing 視窗顯示的關帳日相同。
   3. 對 NBCP-E 的草稿做重算 → 照常成功(歸屬日 NULL)。
   4. T7、T9 的測試裡各有一條「歸屬日在關帳日以前被擋」的情況,而且是直接打 API 測,不經過畫面。
7. **背景**:凍結放在 Service、不依賴 AP 的關帳,是 Phase 5 文件 §七的設計,搬到 PBSC 後邏輯不變。補登時歸屬日落在已關帳月擋下、關帳限 `Tax Refund Manager`(§2.8 #19,待確認 CheckList 第 56 項);日後要改掛開放月,只改 `CheckFrozen` 與呼叫端傳入的日期。

### T6 讀取申報表、預覽明細、帶出 CAP# 與工廠

1. **要做什麼**:在查詢頁工具列上傳申報表(可多選),伺服器依所選出口公司的申報表格式(寧波或天津,§2.5)讀出批次資訊與明細,依報關單號帶出 CAP#、依供货方纳税号對到工廠,在視窗裡列出每個批次與逐列明細;帶不出的列提供輸入、選擇與檢查。這一步只預覽、不寫退稅的表;唯一會寫入的是使用者按「是」代為補上工廠的稅籍號碼(第 4 點第 11 步)。
2. **改完使用者看到什麼**:
   - 選好 Company 後,上傳按鈕旁顯示這家公司的申報表格式:「申報表格式:寧波稅務局」或「申報表格式:天津稅務局」;還沒設定的顯示「申報表格式:未設定」。
   - 按「Upload 申報表(可多選)」選檔 → 跳出「申報表匯入」視窗,一個批次一列:檔案名稱、申報年月、申報批次、可退稅金額(幣別)(明細可退税额加總)、實際退稅金額(幣別)、差異(幣別)、明細筆數、申報日、入帳日(後五欄的輸入與計算在 T7)。讀不到申報年月或批次的,這兩欄顯示「(缺)」。這個視窗金額欄的幣別照 T3 的共通規則,用申報表格式對應的幣別(寧波、天津都是人民幣,顯示 ¥)。
   - 點明細筆數,展開這個批次的申報表逐列資料,欄位依序:序号、关联号、进货凭证号、供货方纳税号、工廠、出口报关单号、CAP#、计税金额(幣別)、退税率%、可退税额(幣別)、實際退稅金額(幣別)、差異(幣別)、出口日期、美元离岸价(US$)、开票日期、商品名称。美元离岸价是申報表上的美元欄位,固定標 US$,不跟著幣別變。表頭不換行;明細區固定高度、預設看得到約 6 列,上下左右都可捲動,往下捲時表頭固定。
   - CAP# 由系統依報關單號帶出,唯讀;帶不出時(§2.3 代碼 1、3、4、6、7)是輸入框。輸入後系統立刻檢查:通過綠框;不通過紅框,並提示原因(例如「CAP# 不存在,或不屬於所選 Company 的出口公司」)。同一個報關單號、對到同一家工廠的各列一起套用;一張報關單對到兩個 CAP# 時依工廠分,不一起套用。
   - 一張報關單對到兩個 CAP#、兩張 BOL 都有這家工廠時(§2.3 代碼 2):CAP# 是下拉,提示「兩張 BOL 都有 {工廠},請選」,逐列選;這家工廠已入帳的那個 CAP# 列出但不能選。
   - 工廠欄:稅籍號碼對到工廠就顯示工廠代號。找不到廠商時(§2.3 代碼 8)是下拉,只列這張 BOL 上還沒設定稅籍號碼的工廠(都設了顯示「BOL 上的工廠都已有稅籍號碼」),旁邊有 ? 說明。選了工廠跳出確認視窗:說明按「是」會把那家工廠在 Vendor 基本資料的 Company Tax ID 更新成這個稅籍號碼,按「否」不更新、回到「請選工廠」;視窗有「到 Vendor IV 查看」連結。按「是」後,這次匯入裡同一個稅籍號碼的列一起對到,不用重新上傳。
   - 擋下、不能確認的列,在工廠欄提示原因:「稅籍號碼對到多家廠商:{工廠清單}」(代碼 9)、「工廠不在這張 BOL」(代碼 10)、「這家工廠已入帳」(代碼 11)。   - 退稅單的幣別跟申報表不同時不能對應(§2.3 代碼 7):系統帶出的 BOL 是這種情況 → 那一列的 CAP# 是輸入框,提示「退稅單幣別(USD)與申報表幣別(RMB)不同,不能對應」;使用者輸入的 CAP# 是這種情況 → 紅框,同樣的提示。括號裡帶出實際的兩個幣別。還沒有退稅單、確認時會補建的 BOL,用補建會得到的幣別比,提示相同。
   - 對到的 BOL 裡有應退稅額算不出來的(§2.4:取不到退稅率、取不到增值稅率)→ 視窗下方列出這些 BOL 的 CAP# 與原因。只提醒,不擋確認入帳;入帳後這張單的差異是空白。還沒有退稅單、確認時會補建的 BOL,用補建會得到的結果判斷。
   - 視窗下方:寧波格式列出每個批次檔案的纳税人名称,看起來跟所選 Company 不是同一家時標紅,只提示、不擋;天津格式的檔案沒有纳税人名称,這一處改顯示「不做公司比對,寫錯公司由 CAP# 檢查擋下」。各批次的錯誤也列在這裡。
   - 視窗顯示目前的差異容許值,帶幣別:依所選出口公司與申報表的幣別,取今天生效的那一筆參數(§2.9)。查不到時顯示「尚未設定退稅參數」並帶出幣別,這個視窗的差異不上底色。
   - 有錯誤的檔案或批次不能確認:
     - 格式設定:這家公司還沒設定申報表格式(「NBCP-E 還沒設定申報表格式」);檔案的版面與設定的格式不符(例如「NBCP-E 設定的是寧波稅務局格式,這個檔看起來是天津稅務局格式」)。這兩種情況該檔不讀明細,錯誤列在視窗下方。
     - 兩種格式都檢查:檔案不是申報表、缺申报年月或批次、同批次只有一張表、出口明細缺某個进货明细的关联号、批次已存在但不能覆蓋(下一項)。
     - 批次已存在(同出口公司、申報年月、申報批次,沒作廢)(2026-12-30 改):
       - 可以覆蓋:視窗下方提示 `{年月}-{批次}: this batch already exists (registered by {登錄者} on {日期}). Confirm will ask whether to overwrite it.`,不算錯誤;預覽時這一批原本的工廠視為還沒入帳,照常比對。
       - 不能覆蓋:顯示錯誤 `Batch {年月}-{批次} already exists and cannot be overwritten. {原因}`,不能確認。原因依序檢查:①舊批次有工廠還有沒取消的補款 `Some tax refunds in it still have supplements. Cancel the supplements first: {CAP#…}`;②舊批次的申報日已關帳;③舊批次的入帳日已關帳;④舊批次任一工廠的實際退稅日已關帳(訊息同 T5 的凍結訊息)。
     - 只有寧波格式:進貨明細加總與表頭不同、同批次的兩張表表頭金額不同。
     - 只有天津格式:一個檔裡出現兩組以上的申报年月與批次、出口明細的退税额與同一個关联号進貨明細可退税额的加總不符。
3. **資料範例**:
   - 寧波格式:Company 選 NBCP-E,用 Ellyn 的 202609 001 兩個原檔在 DEV 預覽(〔推導〕依 §2.5 的 DEV 抽查結果):一列,可退稅金額 5,412,856.22、明細 1,163 列;106 張報關單號都是「1 報關單號在 PBSC 查不到」,CAP# 全部是輸入框。
   - 天津格式:Company 選 TJZYJ-E,用 Rita 的 202609 001 兩個原檔預覽:一列,可退稅金額 831,911.05、明細 154 列(金額與筆數是檔案的實際值,§2.5);沒有纳税人名称。DEV 上帶不帶得出 CAP# 沒有查過,帶不出就是輸入框。
   - 工廠(示意):某一列的供货方纳税号在 `VENDOR.CompanyTaxId` 找不到 → 代碼 8,工廠欄下拉列出這張 BOL 上還沒設稅籍號碼的工廠(例如 HBYK);選 HBYK、按「是」→ `VENDOR` 中 HBYK 的 `CompanyTaxId` 補上這個稅籍號碼、`CAPLogs` 多一筆,這批同稅號的列都對到 HBYK。
4. **要改的地方**:
   1. 確認步驟(交給 Steve,本包不跑):正式站 `B_Customs_Declaration_Summary.CustomNO` 的填寫完整度,由 Steve 在開始本 Todo 前用 `D:\Claude Cowork\BQL\Payment Mgmt\docs\抽查-CustomNO填寫完整度_Production.sql` 在正式站抽查(待確認 CheckList 第 55 項)。結果多半對得到 → 自動帶出是主要路徑;多半對不到 → 使用者輸入 CAP# 是主要路徑,畫面不用改,但要在完成回報裡寫明。
   2. 確認步驟(本機,寫讀檔程式前):後端現在能讀 Excel 的只有 Aspose.Cells〔查證〕(`PBSC.CAP.WebApi\PBSC.CAP.WebApi.csproj` 第 65-66 行,`..\ExternalDll\Aspose.Cells.dll`;用例 `PBSC.CAP.WebApi\Services\ContainerArrangementService.cs` 第 14823、14883 行的 `new Workbook(excelContent)`)。整個 repo 的 .cs 找不到 `SetLicense`、`new License(`〔查證〕(2026-11-16 以這兩個字串搜尋 `D:\Source Code\WEB\PBSC.CAP.WebApi\` 底下所有 .cs,0 筆),所以可能是以評估模式在跑〔推導〕。先寫一小段程式用 Aspose.Cells 讀 `D:\Claude Cowork\BQL\Payment Mgmt\From Ellyn\退稅\` 的兩個 .xls:
      - 讀得到全部列(進貨明細 1,163 列、出口明細 1,043 列,可退税额加總 5,412,856.22)→ 用 Aspose.Cells,不加新套件。同一段程式也讀 `D:\Claude Cowork\BQL\Payment Mgmt\From Rita\` 的兩個天津格式 .xls(進貨明細 154 列、出口明細 133 列,可退税额加總 831,911.05),兩種格式都讀得全才算通過。
      - 打不開 BIFF8 .xls、列數被截斷、或內容被加上評估版的字樣 → 改加 ExcelDataReader 套件(2026-11-09 用 3.7.0 版讀這兩個檔成功,§2.5),並把實測結果回報 Steve。不要改用 OleDb 或 Excel Interop(要在伺服器裝驅動或 Office)。
   3. 確認步驟(DEV,寫 CAP# 檢查前):CAP# 是不是只對到一張 BOL。
      ```sql
      -- CAPBARBELL(DEV)
      SELECT EXPORT_REFERENCE, COUNT(*) AS BOLs
      FROM   PO_BOL
      WHERE  ISNULL(EXPORT_REFERENCE, '') <> '' AND EBWF_STAGE NOT IN ('Canceled')
      GROUP BY EXPORT_REFERENCE HAVING COUNT(*) > 1;
      ```
      - 0 列 → 照第 8 步寫。
      - 有資料 → 第 8 步遇到一個 CAP# 對到多張 BOL 時回失敗訊息「CAP# 對到多張 BOL」,並把查詢結果回報 Steve。
   4. 請求與回應類別:`PBSC.CAP.WebApi\Model\TaxRefund\` 新增 `TaxRefundDeclarationFileModel`(檔名、DeclFormat、Kind 進貨或出口、TaxpayerName(天津格式是 NULL)、DeclareYearMonth、BatchSeq、DeclaredAmount、Lines、Errors)、`TaxRefundDeclarationLineModel`(§2.2 BatchLine 的檔案欄位(含 `SupplierTaxNo`),另帶 `BOL_NO`、`CapNo`、`VENDOR_NO`、`MatchStatus`、`MatchMethod`、原因文字、`WillCreateRefund`、`VendorCandidates`(代碼 8 的工廠下拉)、`CapCandidates`(代碼 2 的 CAP# 下拉,每個帶「這家工廠已入帳、不能選」的旗標))、`TaxRefundDeclarationPreviewModel`(一個批次:檔名、DeclFormat、`Currency`(這種格式申報表的幣別,第 5 步;畫面的金額欄用它標幣別)、`DiffTolerance`(差異容許值,第 9 步;查不到參數時是 NULL)、申報年月、申報批次、纳税人名称、可退稅金額、全部明細列、錯誤)。
   5. 讀檔依格式分兩個類別,放 `PBSC.CAP.WebApi\Services\TaxRefund\`,都實作介面 `ITaxRefundDeclarationReader`(§2.10),輸出同一個結構:
      - 介面一個方法:`Read(byte[] content, string fileName)` → `TaxRefundDeclarationFileModel`。用哪一個類別由第 9 步 `Preview` 依出口公司的格式決定。
      - 介面另有一個唯讀屬性 `Currency`:這種格式的申報表金額是什麼幣別,由各讀檔類別自己定義(§2.5)。`TaxRefundDeclarationReaderNB`、`TaxRefundDeclarationReaderTJ` 都回傳 `RMB`。申報表的幣別只寫在這一處,第 8～10 步要用時從這裡取,不在別的地方另寫 `RMB`。
      - 兩個類別共用的讀值規則:讀值先看型別,字串就去掉逗號再用 `CultureInfo.InvariantCulture` 轉 decimal、日期用 `yyyy-MM-dd` 轉;如果是數字或日期型別(使用者另存成 .xlsx 時可能發生)就直接用。欄名比對前先去掉所有空白,用欄名開頭比對(兩種格式的欄名有少數不同,§2.5)。不要從檔名解析批次號:Ellyn 的進貨檔名多了「 1」(`…【202609-001】 1.xls`),Rita 的檔名沒有批次號。進貨明細另讀「供货方纳税号」(天津)/「供货方纳税人识别号」(寧波)放進 `SupplierTaxNo`;兩種欄名開頭都是「供货方纳税」,用開頭比對即可〔推導:§2.5 兩種欄名〕。
      - `TaxRefundDeclarationReaderNB`(寧波格式,規則照 §2.5「寧波稅務局」):
        - 第 1 列判斷進貨或出口;前 5 列掃整列,用規則運算式取 `申报年月[:：](\d{4})年(\d{2})月`、`申报批次[:：](\d+)`(補滿 3 碼)、`申报退税额[:：]([\d,\.]+)`、`纳税人名称[:：](.+)`。
        - 找第一格是「序号」的列當標題列,把每格去掉空白後建「欄名 → 欄號」對照;之後遇到重複的標題列就跳過。
        - 明細列:第 0 欄 8 位數字且第 1 欄 17 位數字;其他列(欄號列、簽章、頁尾)跳過。
        - `DeclaredAmount` 用進貨明細可退税额加總;與表頭「申报退税额」差超過 0.005 → 加錯誤。
      - `TaxRefundDeclarationReaderTJ`(天津格式,規則照 §2.5「天津稅務局」):
        - 第 1 列是標題列,建「欄名 → 欄號」對照;有「可退税额」欄的是進貨明細,有「出口货物报关单号」欄的是出口明細。第 2 列起每一列都是明細;整列空白的跳過。
        - 申報年月、申報批次取每一列的「申报年月」「申报批次」欄(批次補滿 3 碼);一個檔裡出現兩組以上 → 加錯誤,這個檔不拆成多個批次。
        - `TaxpayerName` 是 NULL。`DeclaredAmount` 用進貨明細可退税额加總(沒有表頭可以核對)。
        - 出口明細每一列的「退税额」要等於同一個关联号進貨明細可退税额的加總,差超過 0.005 → 加錯誤。這項檢查要兩個檔都讀完才能做,放在第 9 步 `Preview` 分組之後。
   6. `TaxRefundBatchRepository.GetBOLNoByCustomNo(customNo18 清單)` → 每個 18 碼對到的 BOL_NO 清單與來源。先查 PBSC 海關預錄單;某個 18 碼在那裡查不到,再查以前使用者輸入過的對應(§2.8):
      ```sql
      SELECT DISTINCT
             LEFT(REPLACE(REPLACE(REPLACE(ISNULL(CustomNO,''),' ',''),CHAR(9),''),CHAR(13),''), 18) AS CustomNo18,
             BOLNO
      FROM   B_Customs_Declaration_Summary
      WHERE  Status <> 0 AND ISNULL(BOLNO,'') <> ''
        AND  LEFT(REPLACE(REPLACE(REPLACE(ISNULL(CustomNO,''),' ',''),CHAR(9),''),CHAR(13),''), 18) IN (…);

      SELECT DISTINCT L.CustomsDeclarationNo18 AS CustomNo18, L.BOL_NO AS BOLNO
      FROM   C_PM_TaxRefund_BatchLine L JOIN C_PM_TaxRefund_Batch B ON B.UID = L.BatchUID
      WHERE  L.MatchMethod = 1 AND B.Status <> -1 AND L.CustomsDeclarationNo18 IN (…);
      ```
      第二段只取 `MatchMethod = 1`:下拉選的 CAP#(`MatchMethod 2`)不拿來當下次的自動帶出(§2.8)。
      IN 清單用 `InListExtension`(§2.10);清單是空的直接回傳空結果。查詢寫在本包自己的 Repository,不改 `CustomPredeclarationRepository.cs`。
   7. `TaxRefundRepository.GetRefundsByBOLNo(bolNo 清單)`:回傳 BOL_NO、`PO_BOL` 有沒有這張、`EXPORT_REFERENCE`(CAP#)、`EXPORT_COMPANY`、沒作廢的退稅單 UID、Status(`PO_BOL` LEFT JOIN `Status <> 0` 的 `C_PM_TaxRefund`)。`TaxRefundRepository.GetFactoriesByBOLNo(bolNo 清單)`:工廠層的 `BOL_NO`、`VENDOR_NO`、`BatchUID`、`Status`,以及工廠的 `VENDOR.CompanyTaxId`(代碼 8 的下拉只列空白的)。`TaxRefundRepository.GetVendorsByTaxNo(稅籍號碼清單)`:`VENDOR` 中 `CompanyTaxId` 去空白後在清單裡的 `VENDOR_NO` 與 `CompanyTaxId`(一個稅籍號碼可能對到多家)。`TaxRefundRepository.GetBOLNoByCapNo(capNo)`:`PO_BOL.EXPORT_REFERENCE = @CapNo AND EBWF_STAGE NOT IN ('Canceled')` 的 BOL_NO 清單。`TaxRefundBatchRepository.Exists(exportCompany, declareYearMonth, batchSeq)`。
   8. `TaxRefundBatchService.CheckBOL(exportCompany, bolNo, declCurrency)`(私有,預覽與 CAP# 檢查共用;`declCurrency` 是申報表格式的幣別,由呼叫端從讀檔類別的 `Currency` 取,第 5 步)依序判斷 §2.3 的對應結果:`PO_BOL` 找不到 3 → 別家公司 4 → 沒有退稅單時,用 T2 的 `CreateOne` 的檢查部分(不寫入)判斷補建得了嗎,補建不了 6(原因帶 T2 的略過原因)→ 幣別跟申報表不同 7 → 都通過是 0,沒有退稅單的另外標 `WillCreateRefund`。已有退稅單、別的工廠已入帳的 BOL 照樣通過:同一張 BOL 的其他工廠可以入新批次,工廠的檢查在下一個方法。
      - 工廠的判斷另寫一個私有方法 `ResolveFactory(supplierTaxNo, 候選 BOL 清單, 使用者選的工廠或 CAP#)`,預覽與 CAP# 檢查共用,照 §2.3 的判斷順序:稅籍號碼用 `GetVendorsByTaxNo` 對工廠,對到多家時只留候選 BOL 上的工廠,仍多家 → 9;對不到 → 8(下拉列出候選 BOL 上 `CompanyTaxId` 空白的工廠);工廠不在任何候選 BOL 的工廠層、或那一列是 `Status = −1` → 10;候選有兩張 BOL 都有這家工廠 → 2(兩張都已入帳 → 11),使用者選了 CAP# 才往下;那張 BOL 的這家工廠已入帳 → 11;都通過是 0。工廠清單用 `GetFactoriesByBOLNo`;沒有退稅單、確認時要補建的 BOL,用補建會得到的工廠清單(T2 第 8 步)。
      - 幣別的檢查放在最後一關:有退稅單的,拿退稅單的 `Currency` 跟 `declCurrency` 比;沒有退稅單、補建得了的,拿 `CreateOne` 檢查部分判出來的幣別(補建會存進 `Currency` 的那個值)比。不同就是 7,原因文字「退稅單幣別({退稅單幣別})與申報表幣別({申報表幣別})不同,不能對應」。
      - 放在最後是因為要先知道這張 BOL 的退稅單是哪一張、或補建會得到什麼幣別;沒有退稅單的 BOL 要走完代碼 6 的判斷才有幣別可以比。
      - 這一關的比較寫成不碰資料庫的純方法,放 T2 的 `TaxRefundCurrencyHelper`:`CheckDeclarationCurrency(refundCurrency, declCurrency)`,兩個幣別相同回通過,不同回代碼 7 與上面的原因文字。`refundCurrency` 由 `CheckBOL` 給:有退稅單的給退稅單的 `Currency`;沒有退稅單、補建得了的給 `CreateOne` 檢查部分判出來的幣別(T2 `ResolveCurrency` 的結果)。T7 在交易內補建後再比一次也呼叫它(T7 第 4 點第 3 步)。怎麼測第 14 步用假資料直接呼叫它,測試程式跟 T2 的放在一起。
   9. `TaxRefundBatchService.Preview(exportCompany, files)` → `List<TaxRefundDeclarationPreviewModel>`:
      - 先取這家公司的申報表格式:`TaxRefundService.GetCurrentDeclFormat(exportCompany)`(T3)。沒有設定 → 每個檔的錯誤都是「{出口公司} 還沒設定申報表格式」,不讀檔。
      - 逐個檔判斷版面:第 1 列有「关联号」欄名的是天津格式;第 1 列是表名(含「进货明细申报表」或「出口明细申报表」)的是寧波格式;兩種都不是 → 這個檔的錯誤「不是出口退稅申報表」。版面與設定的格式不符 → 這個檔的錯誤「{出口公司} 設定的是{設定的格式名稱}格式,這個檔看起來是{判斷出的格式名稱}格式」,不讀明細。
      - 版面相符的檔,用對應格式的讀檔類別(第 5 步)讀出來;`DeclFormat` 填這次用的格式,`Currency` 填這個讀檔類別的 `Currency`。`DiffTolerance` 用 `TaxRefundService.GetCurrentParam(exportCompany, 這個 Currency)`(T3)取那一筆的容許值,查不到是 NULL;前端用它顯示容許值、算 §2.9 第 3 條的底色,NULL 時顯示提示、不上底色。
      - 依 (DeclareYearMonth, BatchSeq) 分組;做第 2 點列的檢查(天津格式的「出口明細退税额 = 同一個关联号進貨明細可退税额加總」在這裡做)。
      - 進貨明細每列用关联号找出口明細 → 報關單號前 18 碼 → 第 6 步:查不到 1;對到的每張 BOL 走第 8 步的 `CheckBOL`(`declCurrency` 傳這個批次的 `Currency`),通過的是候選 BOL → 第 8 步的 `ResolveFactory` 依這一列的 `SupplierTaxNo` 定工廠與 BOL。一張報關單對到兩個 CAP# 時依工廠自動分,不是整張報關單套同一張 BOL。帶出的 CAP# 取那張 BOL 的 `EXPORT_REFERENCE`;來源是以前使用者輸入的,`MatchMethod` 記 1;使用者用下拉選的記 2。
      - 對應結果是 0 的 BOL 裡,應退稅額算不出來的列進回應的提醒清單(BOL_NO、CAP#、原因):有退稅單的看 `RefundAmountExpected` 是不是 NULL;沒有退稅單的看 `CreateOne` 檢查部分算出來的結果。提醒不改對應結果,也不擋 T7 的確認。
   10. `TaxRefundBatchService.CheckCapNo(exportCompany, capNo, supplierTaxNo, replaceBatchUID)` → 對應結果、BOL_NO、工廠與訊息:CAP# 用 `GetBOLNoByCapNo` 找;找不到回「CAP# 不存在」;多張回「CAP# 對到多張 BOL」;一張 → 第 8 步的 `CheckBOL`,通過再走 `ResolveFactory`(候選只有這一張)。`CheckBOL` 要的 `declCurrency` 由後端自己取:用 `GetCurrentDeclFormat(exportCompany)`(T3)找到這家公司的格式,再讀對應讀檔類別的 `Currency`;不由前端傳。`replaceBatchUID`(選填,2026-12-30 加)是預覽帶出、要被覆蓋的舊批次:判斷工廠已入帳時排除那一批。
   11. 代為補稅籍號碼:`TaxRefundBatchService.SetVendorTaxId(exportCompany, bolNo, vendorNo, taxNo)`,端點 `POST TaxRefund/Vendor/SetTaxId`(名稱由 Will 決定)。依序檢查,不通過回失敗訊息、不寫入:
      1. `vendorNo` 是這張 BOL 工廠層的工廠(沒有退稅單、確認時要補建的 BOL,用補建會得到的工廠清單)。
      2. 那家工廠的 `VENDOR.CompanyTaxId` 目前是空白;有值 → 失敗訊息「這家工廠已有稅籍號碼,請到 Vendor IV 修改」,不改既有值。

      都通過後,一個交易寫 `VENDOR.CompanyTaxId`(填 `taxNo`)、`ModifiedBy`、`ModifiedOn` 與一筆 `CAPLogs`(§2.2 末段)。`Tax Refund User` 就能呼叫,不檢查 `IsManager()`;不檢查凍結〔推導:不動退稅的申報與入帳資料〕。這一步在確認入帳之前就寫入,使用者之後取消匯入也不回復〔推導:按「是」就更新〕。成功後前端重跑同一批的對應(同稅號的列一起對到,不用重新上傳)。
   12. Controller:`POST TaxRefund/Declaration/Preview`,以 multipart/form-data 收檔,寫法照 `PBSC.CAP.WebApi\Controllers\ContainerArrangementController.cs` 第 380-425 行〔查證〕(`[DisableRequestSizeLimit]`、從 `Request.Form` 與 `Request.Form.Files` 讀)。表單欄位帶 `exportCompany`。副檔名限 .xls、.xlsx。`POST TaxRefund/Declaration/CheckCapNo`(JSON)。`POST TaxRefund/Vendor/SetTaxId`(JSON,第 11 步)。
   13. 前端:選 Company 後呼叫 `POST TaxRefund/DeclFormat/List`(T3;回應另帶今天生效的那一筆),在上傳按鈕旁顯示申報表格式。工具列的上傳按鈕(`<input type="file" multiple>`),選檔後以 `FormData` 呼叫第 12 步,把結果顯示在「申報表匯入」對話框;明細表格、CAP# 輸入框(離開欄位時呼叫 `CheckCapNo`,結果套用到同一個報關單號、同一家工廠的各列)、代碼 2 的 CAP# 下拉、代碼 8 的工廠下拉與確認視窗(按「是」呼叫 `Vendor/SetTaxId`,成功後重跑這一批的對應;按「否」回到「請選工廠」)。「到 Vendor IV 查看」連結同 T3 的廠商稅籍查詢。**選到的檔案物件留在前端的狀態裡**,T7 確認時要連同使用者填與選的欄位再送一次(後端不保留上傳的檔案)。
5. **不要做的事**:
   - 不要寫死表頭與明細的欄位位置;兩個檔的位置不同,兩種格式的欄位順序也不同(§2.5)。
   - 不要把兩種格式的讀法寫在同一個類別裡用 if 分開;一種格式一個類別,日後多一種格式只加類別。
   - 不要因為檔案裡的纳税人名称與所選公司不同就擋下;只顯示讓使用者自己看。天津格式沒有纳税人名称,不做公司比對。兩種格式真正寫錯公司的情況都由對應結果 4 擋住,不會寫到別家的單。
   - 不要讓使用者在上傳時自己選格式;格式只看 `C_PM_TaxRefund_DeclFormat` 的設定,選錯格式的檔用版面判斷擋下。
   - 不要把上傳的檔案或讀出的結果存在伺服器的記憶體或暫存檔等確認;API 站台可能重啟或有多個執行個體,確認時由前端重送檔案最單純。
   - 使用者輸入的 CAP# 不要寫回 `B_Customs_Declaration_Summary`;那張表由海關預錄單功能維護。
   - 退稅單幣別跟申報表不同時,不要換算後對上去,也不要跳過這項檢查:申報表的金額是人民幣,拿去跟別種幣別的應退稅額算差異沒有意義。
   - 申報表的幣別不要散寫在各處:只寫在讀檔類別的 `Currency`(第 4 點第 5 步)。
   - 不要改已經有值的 `CompanyTaxId`:有值的要改,到 Vendor IV 改(只補空白是 Steve 定的範圍)。
   - 不要另建工廠稅號對照表:稅籍號碼只存在 PBSC 廠商主檔,多一份就多一處要同步。
   - 稅籍號碼對到多家廠商、限縮到這張 BOL 後仍多家時,不要自己挑一家:擋下(代碼 9)。
   - 不要為了代為補稅籍號碼去改 Vendor IV 的程式;本包自己寫 `VENDOR` 與 `CAPLogs`(§2.2 末段)。
6. **怎麼測**:
   1. 不帶 `exportCompany` 上傳 → 回失敗訊息,不讀檔。
   2. Company 選 NBCP-E(上傳按鈕旁顯示「申報表格式:寧波稅務局」),用 Postman(form-data,兩個檔)或前端上傳 `D:\Claude Cowork\BQL\Payment Mgmt\From Ellyn\退稅\` 兩個 .xls → 一列:申報年月 202609、申報批次 001、纳税人名称宁波镇华健身器材有限公司、可退稅金額 5,412,856.22、明細 1,163 列;DEV 上報關單號都帶不出 CAP#。
   3. 只上傳進貨檔 → 錯誤「缺出口明細」;上傳 `2026年出口退税明细20260901.xlsx` → 錯誤「不是出口退稅申報表」。
   4. 把進貨檔另存成 .xlsx 再上傳 → 結果與 .xls 相同。
   5. 自動帶出的正向測試:DEV 找一筆 18 碼數字的 `CustomNO`,確認它的 BOLNO 有退稅單:
      ```sql
      -- CAPBARBELL(DEV)
      SELECT S.CustomNO, S.BOLNO, S.Status, T.UID AS TaxRefundUID, T.Status AS TaxRefundStatus
      FROM   B_Customs_Declaration_Summary S
             LEFT JOIN C_PM_TaxRefund T ON T.BOL_NO = S.BOLNO AND T.Status <> 0
      WHERE  S.Status <> 0 AND LEN(LTRIM(RTRIM(S.CustomNO))) = 18 AND LTRIM(RTRIM(S.CustomNO)) NOT LIKE '%[^0-9]%';
      ```
      用 Excel 把出口明細檔某一列的报关单号改成那個 `CustomNO` + `001`,另存 .xls 上傳 → 那幾列帶出該 BOL 的 CAP#、唯讀,其他仍是輸入框。找不到可用的資料,或要在 DEV 加測試列,先問 Steve。
   6. 在輸入框輸入:不存在的 CAP# → 紅框「CAP# 不存在」;DJCP-E 的 CAP#(所選是 NBCP-E)→ 紅框;NBCP-E 有退稅單的 CAP# → 綠框,同一個報關單號、同一家工廠的其他列一起帶入;NBCP-E 一張還沒有退稅單、但有可納入工廠發票的 BOL → 綠框,標示確認時會補建。
   7. 同一張 BOL 的另一家工廠入第二批(T7 完成後補測):一張 BOL 有一家工廠已在某批次入帳,在另一個批次輸入它的 CAP#、那一列是另一家工廠 → 通過;那一列是已入帳的那家工廠 → 擋「這家工廠已入帳」。
   8. 預覽後查 CAPBARBELL(DEV):`C_PM_TaxRefund_Batch`、`C_PM_TaxRefund_BatchLine`、`C_PM_TaxRefund`、`C_PM_TaxRefund_Factory` 都沒有新資料。
   9. 唯讀 token 呼叫 `Declaration/Preview`、`Declaration/CheckCapNo` → 401。
   10. 天津格式:Company 選 TJZYJ-E(顯示「申報表格式:天津稅務局」),上傳 `D:\Claude Cowork\BQL\Payment Mgmt\From Rita\` 兩個 .xls → 一列:申報年月 202609、申報批次 001、可退稅金額 831,911.05、明細 154 列;視窗下方不顯示纳税人名称,顯示「不做公司比對,寫錯公司由 CAP# 檢查擋下」。
   11. 格式不符:Company 選 NBCP-E 上傳 Rita 的天津檔 → 錯誤「NBCP-E 設定的是寧波稅務局格式,這個檔看起來是天津稅務局格式」;Company 選 TJZYJ-E 上傳 Ellyn 的寧波檔 → 錯誤「TJZYJ-E 設定的是天津稅務局格式,這個檔看起來是寧波稅務局格式」。兩種都不能確認。
   12. 沒設定格式:用 SQL 把 DJCP-E 在 `C_PM_TaxRefund_DeclFormat` 的那一筆改成 `Status = 0`(CAPBARBELL(DEV))→ 選 DJCP-E 顯示「申報表格式:未設定」,上傳任一檔 → 錯誤「DJCP-E 還沒設定申報表格式」;測完改回 `Status = 1`。
   13. 天津格式的金額檢查:用 Excel 把 Rita 出口明細檔某一列的「退税额」改掉,另存 .xls 上傳 → 錯誤指出出口明細退税额與進貨明細可退税额不符,不能確認。
   14. 幣別跟申報表不同(§2.3 代碼 7),Company 選 NBCP-E、用第 2 步的寧波檔預覽後測:
       - 已有退稅單:挑一張 NBCP-E 有退稅單(100、不在任何批次)的 BOL,用 SQL 暫時把它的 `C_PM_TaxRefund.Currency` 改成 `USD`(CAPBARBELL(DEV))→ 在輸入框輸入它的 CAP# → 紅框「退稅單幣別(USD)與申報表幣別(RMB)不同,不能對應」。改回 `RMB` 再輸入一次 → 綠框。
       - 確認時要補建的 BOL:用單元測試、假資料測,不改 DEV 的工廠發票。直接呼叫第 4 點第 8 步的 `TaxRefundCurrencyHelper.CheckDeclarationCurrency`:補建會得到 `USD`、申報表是 `RMB`(`refundCurrency` 給 `USD`、`declCurrency` 給 `RMB`)→ 代碼 7,原因文字「退稅單幣別(USD)與申報表幣別(RMB)不同,不能對應」;兩個都給 `RMB` → 通過。整張 BOL 的納入發票都是 `USD` 時補建會得到 `USD`,已在 T2 怎麼測第 12 步測過。DEV 上只看正常的情況:輸入一張還沒有退稅單、有可納入工廠發票的 NBCP-E BOL 的 CAP# → 綠框,標示確認時會補建(同第 6 步)。
       - 預覽的回應裡,批次的 `Currency` 是 `RMB`;視窗的金額欄名帶 ¥。
   15. 差異容許值:視窗顯示的容許值是 NBCP-E、`RMB` 今天生效那一筆的值(T2 怎麼測第 1 步放的是 7),帶 ¥;預覽的回應裡,批次的 `DiffTolerance` 是同一個值。用 SQL 把那一筆暫時改成 `Status = 0`(CAPBARBELL(DEV))再預覽 → `DiffTolerance` 是 NULL,視窗顯示「尚未設定退稅參數:RMB」;測完改回 `Status = 1`。
   16. 算不出應退稅額的提醒:挑一張預覽會對到的 NBCP-E 草稿,用 SQL 暫時把它的 `RefundAmountExpected` 改成 NULL(CAPBARBELL(DEV))→ 預覽視窗下方列出它的 CAP#,CAP# 那一格照常通過、可以確認;測完改回。
   17. 稅籍號碼對工廠(只動 DEV;測前先在 DEV 的 `VENDOR` 補稅籍號碼或用第 4 點第 11 步補,測完還原,CAPBARBELL(DEV)):
       - 稅籍號碼找不到廠商 → 工廠欄下拉只列這張 BOL 上 `CompanyTaxId` 空白的工廠;選一家、按「否」→ 回到「請選工廠」,`VENDOR` 沒變;選一家、按「是」→ 那家工廠的 `CompanyTaxId` 有值,`CAPLogs` 多一筆 `LOG_TYPE_FOR_Vendor_Info_EDIT`,DEV 的 Vendor IV Edit Log 看得到;同稅號的其他列一起對到,不用重新上傳。
       - 用 Postman 對已有 `CompanyTaxId` 的工廠呼叫 `Vendor/SetTaxId` → 失敗訊息「這家工廠已有稅籍號碼,請到 Vendor IV 修改」,值不變。
       - 同一個稅籍號碼掛兩家廠商,BOL 上只有其中一家 → 自動對到那一家;BOL 上兩家都有 → 擋「稅籍號碼對到多家廠商:{工廠清單}」。
       - 稅籍號碼對到的工廠不在這張 BOL → 擋「工廠不在這張 BOL」;工廠層 `Status = −1` 的工廠也一樣。
   18. 一張報關單對到兩個 CAP#(DEV 找不到這種資料、要加測試列時,同第 5 步先問 Steve):兩張 BOL 的工廠不同 → 依工廠自動分到各自的 CAP#;兩張都有同一家工廠 → CAP# 下拉「兩張 BOL 都有 {工廠},請選」,這家工廠已入帳的那個 CAP# 不能選;兩張都已入帳 → 擋「這家工廠已入帳」。
   19. 唯讀 token 呼叫 `Vendor/SetTaxId` → 401。
7. **背景**:申報表的金額是人民幣、退稅單的幣別依發票,兩邊不同時不能對應,是 Steve 定的做法(§2.5、§2.8)。申報表格式依出口公司、天津格式的讀法與格式不符的提示,照 Steve 確認過的互動雛型與 Rita 提供的天津原檔(§2.5、§2.8)。上傳流程與明細欄位照 Steve 確認過的互動雛型 `D:\Claude Cowork\BQL\Payment Mgmt\docs\雛型-退稅入帳登錄.html`(出口公司必選、多選上傳、同批次兩張表合成一列、申報年月與申報批次分兩欄、明細可展開、CAP# 帶不出時輸入並檢查、容許值)。CAP# 的檢查條件「存在、而且屬於所選 Company 的出口公司」是 Steve 定的;輸入的 CAP# 要存下來,怎麼讓下次直接帶出是本包先照做的預設(§2.8)。報關單號對回 BOL 的路徑是 Phase 5 文件 §十 #20 已定的方向;搬到 PBSC 後整條路徑都在同一個庫。容許值與底色是老闆指定的原則(會議紀錄 `D:\Claude Cowork\BQL\Payment Mgmt\Recap.docx`;Phase 5 文件 §2.7 R2、R3):會議說 1 美元;退稅單的金額跟著發票的幣別(目前三家都是人民幣),所以參數依出口公司與幣別各存一筆,金額的單位就是那一筆的幣別(§2.8 #21)。上傳視窗還沒有退稅單可看,容許值用申報表的幣別取(§2.9)。依供货方纳税号對到工廠、拿掉「已在別的批次」的擋法、一張報關單兩個 CAP# 依工廠分:會計 Excel(2026 DJCP)同一個 CAP# 的不同工廠分在不同月份申報(204 個 CAP# 一個申報日、157 個兩個、12 個三個),Rita 的天津申報檔一個 CAP# × 一家供貨方只有一張增值稅發票、一張報關單可對到兩個 CAP#,所以實際退稅的最小單位是 BOL × 工廠。稅籍號碼存 PBSC 廠商主檔、匯入時由會計代為補上空白值,是 Steve 定的做法:會計對到工廠時順手補,不用另找有 Vendor IV 編輯權限的人。

### T7 確認入帳登錄:逐列實際退稅金額、申報日與入帳日、建立申報批次

1. **要做什麼**:使用者收到退稅款後,在預覽視窗確認逐列實際退稅金額、補齊 CAP#、填申報日與入帳日;確認後一次建立申報批次,把這批對到的工廠寫成已入帳(BOL 的工廠全部入帳是已退稅,否則部分已退),差異依 CAP# 與工廠歸到 BOL × 工廠。
2. **改完使用者看到什麼**:
   - 展開明細的「實際退稅金額(幣別)」可以輸入,預設帶入可退税额(幣別的顯示照 T3 的共通規則,T6)。改了以後,該列差異、批次列的實際退稅金額(各列加總)與差異、視窗的合計即時更新;超過容許值的列與批次有底色。容許值是預覽帶出的那一個:所選出口公司、申報表幣別今天生效的那一筆(T6);查不到參數時不上底色。
   - 每個批次填申報日、入帳日,兩個都必填(yyyy-MM-dd;入帳日預設今天,申報日預設空白),都不能晚於今天(等於今天可以)。「今天」用伺服器日期,不用瀏覽器時間(§2.9)。
   - 按「確認入帳」:入帳日沒填 → 提示、那一格紅框;申報日沒填 → 同樣處理;有批次的申報日或入帳日晚於今天 → 提示「申報日、入帳日不能晚於今天(yyyy-mm-dd),共 N 個批次」(括號裡帶出今天的日期);還有 CAP# 沒填或沒選 → 提示「還有 N 列 CAP# 對不到,請展開明細輸入」;還有工廠沒選 → 提示「還有 N 列要選工廠:請在明細的「工廠」欄選工廠並確認」;還有列檢查沒通過 → 提示「有 N 列檢查沒通過(CAP# 不對、工廠不在這張 BOL,或這家工廠已入帳),請修正後再確認入帳」。檢查順序是入帳日、申報日、日期不能晚於今天、CAP#、工廠、檢查沒通過,有任一項視窗就不關。都通過才寫入。
   - 寫入成功後視窗關閉,查詢頁重新查詢;這次分到的出口月份前面出現展開符號,展開看得到這次的申報年月、申報批次。
   - 沒有「先申報、之後再登入帳」的流程,入帳後也不能再指定 BOL 或重新比對;登錄錯了,重新上傳同一批次並確認覆蓋,或由 `Tax Refund Manager` 作廢批次(T9);只改實際退稅日或金額用 T12。
   - 重複上傳覆蓋(2026-12-30):有可以覆蓋的舊批次時(T6),按「確認入帳」通過上面的檢查後跳出 Overwrite Existing Batches 視窗,列出每個舊批次的申報日、入帳日、實際退稅額、登錄者與日期,並提醒舊批次在 T12 改過的實際退稅日與金額會被新檔案取代。按 No 什麼都不改;按 Yes 才寫入。所有能上傳的人都可以覆蓋,不限 `Tax Refund Manager`;覆蓋不必填原因。
   - 申報表存成附件(2026-12-30):確認入帳成功的批次,這次上傳的申報表檔案存成附件,掛在這個批次底下;一次上傳好幾個批次時,每個批次只存自己的檔案。檔案存不進去,這個批次就不入帳,視窗顯示原因,使用者可以重按確認入帳。
3. **資料範例**(示意):
   - 確認前:BOL 3317484280705(CAP# CA38-301)退稅單 100,S 2,467.20,兩家工廠:甲 1,622.12、乙 845.08(575.22 + 269.86)。批次 202609 001 中,報關單號對到它的三列,第一列的供货方纳税号是甲、後兩列是乙,可退税额 1,622.12、575.22、269.86。
   - 使用者把第一列的實際退稅金額改成 1,621.47,申報日 2026-10-23、入帳日 2026-10-27,確認入帳:
     - 那三列 `ActualRefundAmount` 1,621.47、575.22、269.86,`VENDOR_NO` 分別是甲、乙、乙,`SupplierTaxNo` 是檔案原值。
     - 工廠層:甲 `BatchUID` 是這一批、`DeclarationDate 2026-10-23`、`DeclaredRefundAmount 1,622.12`、`ActualRefundDate 2026-10-27`、`ActualRefundAmount 1,621.47`、`DifferenceAmount -0.65`;乙同樣寫入,差異 0.00。
     - 退稅單 `Status 400`、`DeclaredRefundAmount 2,467.20`、`ActualRefundAmount 2,466.55`、`DifferenceAmount -0.65`;差異落在這張 BOL 的出口月份。
     - 批次 `DeclaredAmount` 5,412,856.22、`ReceivedAmount` 5,412,855.57。批次的其他 BOL 不受影響。
   - 部分入帳(示意):同一張 BOL,這一批只有甲的那一列 → 甲寫入,乙的 `BatchUID` 仍是 NULL,退稅單 `Status 300`、`DeclaredRefundAmount 1,622.12`、`ActualRefundAmount 1,621.47`、`DifferenceAmount -0.65`(只算甲)。乙下一批入帳後,退稅單變 400。
4. **要改的地方**:
   1. 前提:T2、T5、T6 完成。
   2. `TaxRefundService.RegisterFactoryRefund(refundUID, vendorNo, batchUID, declarationDate, receivedDate, declaredAmount, actualAmount, exportDate, conn, trans)`(名稱由 Will 決定):只限這家工廠還沒入帳,在交易內再查一次(防同一次上傳的兩個批次都有同一家工廠)〔推導〕;寫工廠層的 `BatchUID`、`DeclarationDate`、`DeclaredRefundAmount`、`ActualRefundDate`、`ActualRefundAmount`、`DifferenceAmount = ActualRefundAmount − RefundAmountExpected`(應退稅額是 NULL 時差異存 NULL,照樣入帳,§2.4)、`ExportDate`(對到明細中最早的出口日期);再從工廠層重新加總退稅單的 `DeclaredRefundAmount`、`ActualRefundAmount`、`DifferenceAmount`(§2.2),狀態照 §2.3 重定(100、300、400)。只給 `TaxRefundBatchService` 在它的交易裡呼叫,不開成端點。
   3. `TaxRefundBatchService.RegisterBatches(input, files)`。input:出口公司;每個批次一組:申報年月、申報批次、申報日、入帳日、同意覆蓋的舊批次 UID(沒有要覆蓋時不帶,2026-12-30 加)、使用者輸入的 CAP#(報關單號 18 碼 → CAP#)、使用者用下拉選的 CAP#(報關單號 18 碼 + 工廠 → CAP#,§2.3 代碼 2)、改過的實際退稅金額(关联号 + 序号 → 金額;沒給的等於可退税额)。
      1. 重跑 `Preview`,套上使用者輸入與選的 CAP#,逐個重跑 `CheckCapNo`(查詢都在開交易之前做完)。批次有錯誤(含已存在但不能覆蓋)或還有列不是對應結果 0 → 這個批次回失敗訊息。批次已存在、可以覆蓋時:沒帶同意覆蓋的 UID → `Batch {年月}-{批次} already exists. Please confirm the overwrite.`;帶的 UID 和目前的舊批次不同 → `Batch {年月}-{批次} was changed by someone else after the preview. Please upload the files again.`。退稅單幣別跟申報表不同(§2.3 代碼 7)也在這裡被擋,訊息同 T6。
      2. 申報日、入帳日都必填;申報日或入帳日晚於伺服器今天的日期 → 這個批次回失敗訊息「申報日、入帳日不能晚於今天({今天})」(等於今天可以;今天由後端自己取伺服器日期,不採用前端送來的值,§2.9);入帳日不能早於申報日。三項依這個順序檢查。
      3. `CheckFrozen(申報日)`、`CheckFrozen(入帳日)`(§2.7)。
      4. 一個批次一個交易(§2.10):標了 `WillCreateRefund` 的 BOL 先用 T2 的 `CreateOne` 補建;補建出來的退稅單 `Currency` 跟這個批次申報表格式的幣別(T6 第 4 點第 5 步)不同(比較呼叫 T6 第 4 點第 8 步的 `CheckDeclarationCurrency`)→ Rollback,這個批次回失敗訊息「退稅單幣別({退稅單幣別})與申報表幣別({申報表幣別})不同,不能對應」(第 1 步重跑預覽時已經擋過一次,這裡再比一次,是防預覽之後工廠發票被改)→ 新增批次(Status 1;`DeclFormat` 存這次預覽取到的格式;`TaxpayerName` 寧波格式存檔案表頭的值、天津格式存 NULL;`DeclaredAmount` = 明細可退税额加總;`ReceivedAmount` = 各列實際退稅金額加總;`ExpectedAmount` = 對到的工廠應退稅額加總,NULL 的不計)→ 寫入明細(含 `ActualRefundAmount`、`SupplierTaxNo`、`BOL_NO`、`VENDOR_NO`、`MatchMethod`)→ 依 BOL × 工廠分組,每組呼叫 `RegisterFactoryRefund`(申報退稅額 = 名下各列可退税额加總;實際退稅額 = 名下各列實際退稅金額加總。入帳當下還沒有補款;之後的補款由 T10 加進實際退稅額)→ 把這個批次的檔案上傳到 CapWebAPI `api/Attachment/Upload`(`ApplicationType=TaxRefundBatch`、`DataType=Declaration`、`SourceId=批次 UID`,帶使用者的 token,上傳者就是使用者;批次 UID 在新增批次時由程式產生,Commit 前就有),全部檔案都成功才往下,任一個失敗 → Rollback,這個批次回失敗訊息 `The declaration files could not be saved as attachments: {原因}` → Commit。任何一步不通過就 Rollback,這個批次整批不寫。有同意覆蓋的舊批次時,這個交易的第一步是作廢它(2026-12-30):交易內再讀一次舊批次、要仍然有效(否則回上面「changed by someone else」的訊息);舊批次涉及的每張單照 T9 `RollbackRefund`,撤回原因自動填 `Overwritten by re-uploading batch {年月}-{批次}.`、撤回者是上傳者;舊批次 `Status −1`、`Remark` 寫同一句,明細保留。
      5. 一次上傳好幾個批次時,各批次各自一個交易;回應逐批列出成功或失敗原因。全部成功才關視窗;有失敗的,成功的批次從視窗拿掉,失敗的留在視窗並顯示原因。
      6. 明細一千多列,用 Dapper 對清單執行同一句 INSERT(帶同一個 `trans`)即可;`ProductName` 的參數指定 `DbType.String`。
   4. Controller:`POST TaxRefund/Declaration/Confirm`(multipart:檔案加上 input 的 JSON 欄位,寫法同 T6 第 4 點第 12 步)。
   5. 前端:明細表格的實際退稅金額輸入框與即時加總;批次列的申報日、入帳日輸入框;「確認入帳」照第 2 點的順序檢查,通過後把留在狀態裡的檔案與欄位一起送 `Declaration/Confirm`。入帳日預設的今天與「不能晚於今天」的比較,都用 API 回傳的伺服器日期(`InitialOption` 或 `List` 的回應,T1、T3),不用瀏覽器時間。差異底色照 §2.9 第 3 條。
   6. 設定(2026-12-30):PBSC.CAP.WebApi 加 `TaxRefund:CapWebApiBaseUrl`(CapWebAPI 位址,例 DEV `http://192.168.1.18:8891/v1`);空白時確認入帳一律回附件失敗,不會寫入。CapWebAPI 的 `Attachment.AllowedExtensions` 加 `.xls,.xlsx`(共用設定,加了之後所有使用附件 API 的畫面都能上傳 Excel)。
5. **不要做的事**:
   - 申報日、入帳日「不能晚於今天」不要只在前端檢查,後端也不要拿前端送來的日期當今天:後端用自己的伺服器日期再檢查一次,直接打 API 也要被擋(§2.8、§2.10)。
   - 不要在交易裡用另一條連線查資料:`Preview` 要用到的查詢在開交易前做完,交易裡的每個動作都帶同一組 `(conn, trans)`,否則會讀不到自己還沒 Commit 的資料或互相等鎖。
   - 不要按比例分攤批次的差額,也不要把整批差額放在某一張 BOL;差異只依各列的實際退稅金額跟著 BOL × 工廠走(§2.6、§2.8 #20)。
   - 前端的即時加總只用來顯示;寫入時後端用送來的逐列金額重算,不採用前端算好的合計。
   - 不要讓幣別跟申報表不同的退稅單進批次,也不要換算:已有的退稅單與確認時補建出來的都要比(§2.3 代碼 7);批次表沒有幣別欄,一個批次裡的單都是申報表格式的那個幣別,靠的就是這項檢查。
   - 不要讓前端在確認前或確認後另外上傳申報表:存檔在後端的交易裡做,才不會出現「有入帳、沒檔案」的批次(2026-12-30)。
   - 不提供刪除申報表附件(2026-12-30)。
6. **怎麼測**:
   1. 用 T6 第 6-5 步改過的檔:預覽 → 什麼都不填按「確認入帳」→ 提示入帳日;填入帳日(今天)→ 提示申報日;申報日填明天的日期 → 提示「申報日、入帳日不能晚於今天(今天的日期),共 1 個批次」;申報日改成今天以前的日期、入帳日改成明天 → 同樣的提示;入帳日改回今天 → 提示還有幾列 CAP# 對不到(入帳日等於今天不擋)。
   2. 把對不到的報關單號都輸入 NBCP-E 有退稅單的 CAP#,把對到 BOL 的第一列實際退稅金額減 0.65,申報日 2026-10-23、入帳日 2026-10-27 → 確認入帳。
      ```sql
      -- CAPBARBELL(DEV)
      SELECT UID, Status, DeclareYearMonth, BatchSeq, DeclarationDate, ReceivedDate, DeclaredAmount, ReceivedAmount, ExpectedAmount
      FROM   C_PM_TaxRefund_Batch
      WHERE  ExportCompany = 'NBCP-E' AND DeclareYearMonth = '202609' AND BatchSeq = '001' AND Status <> -1;

      SELECT COUNT(*) AS Lines, SUM(RefundableAmount) AS Refundable, SUM(ActualRefundAmount) AS Actual,
             SUM(CASE WHEN BOL_NO IS NULL THEN 1 ELSE 0 END) AS NoBOL
      FROM   C_PM_TaxRefund_BatchLine WHERE BatchUID = '<批次UID>';

      -- 每個 BOL × 工廠的申報退稅額、實際退稅額要等於名下明細加總(應為 0 列)
      -- 這一段在還沒有補款時核對;有補款的工廠,實際退稅額會多出分到的有效補款,改用 T10 怎麼測的核對 SQL
      SELECT T.BOL_NO, F.VENDOR_NO, F.DeclaredRefundAmount, F.ActualRefundAmount, SUM(L.RefundableAmount) AS SumRefundable, SUM(L.ActualRefundAmount) AS SumActual
      FROM   C_PM_TaxRefund T
             JOIN C_PM_TaxRefund_Factory F ON F.TaxRefundUID = T.UID
             JOIN C_PM_TaxRefund_BatchLine L ON L.BatchUID = F.BatchUID AND L.BOL_NO = T.BOL_NO AND L.VENDOR_NO = F.VENDOR_NO
      WHERE  F.BatchUID = '<批次UID>' AND T.Status <> 0
      GROUP BY T.BOL_NO, F.VENDOR_NO, F.DeclaredRefundAmount, F.ActualRefundAmount
      HAVING F.DeclaredRefundAmount <> SUM(L.RefundableAmount) OR F.ActualRefundAmount <> SUM(L.ActualRefundAmount);

      -- 退稅單的合計與狀態要跟工廠層一致(還沒有補款時;應為 0 列)
      SELECT T.BOL_NO, T.Status, T.ActualRefundAmount, X.SumActual, X.Entered, X.Active
      FROM   C_PM_TaxRefund T
             CROSS APPLY (SELECT SUM(CASE WHEN F.BatchUID IS NOT NULL THEN F.ActualRefundAmount END) AS SumActual,
                                 SUM(CASE WHEN F.BatchUID IS NOT NULL THEN 1 ELSE 0 END) AS Entered,
                                 SUM(CASE WHEN F.Status = 1 THEN 1 ELSE 0 END) AS Active
                          FROM   C_PM_TaxRefund_Factory F WHERE F.TaxRefundUID = T.UID) X
      WHERE  T.Status <> 0
        AND  EXISTS (SELECT 1 FROM C_PM_TaxRefund_Factory F WHERE F.TaxRefundUID = T.UID AND F.BatchUID = '<批次UID>')
        AND  (   ISNULL(T.ActualRefundAmount, 0) <> ISNULL(X.SumActual, 0)
              OR T.Status <> CASE WHEN X.Entered = 0 THEN 100 WHEN X.Entered < X.Active THEN 300 ELSE 400 END);
      ```
      → 批次 Status 1、`DeclFormat` 是 `NB`(把第一段 SQL 的欄位加上 `DeclFormat`、`TaxpayerName` 來看);明細 1,163 列、`Refundable` = `DeclaredAmount` = 5,412,856.22、`Actual` = `ReceivedAmount`、`NoBOL` 0;後兩段 0 列;改過金額的那家工廠 `DifferenceAmount = ActualRefundAmount − RefundAmountExpected`,其他工廠與 BOL 的差異不受這 0.65 影響;明細每一列的 `VENDOR_NO`、`SupplierTaxNo` 有值;對到的單是 400 或 300(這批沒涵蓋全部工廠的);`TaxpayerName`、`ProductName` 是中文不是問號。天津格式另外測一次:Company 選 TJZYJ-E 上傳 Rita 的兩個檔並確認入帳(CAP# 帶不出的要輸入 TJZYJ-E 的 CAP#;DEV 湊不出足夠的 BOL 時回報 Steve,不要為了測試改 PBSC 既有的資料)→ 批次的 `DeclFormat` 是 `TJ`、`TaxpayerName` 是 NULL、`DeclaredAmount` 831,911.05、明細 154 列。
   3. 同一批次再上傳(2026-12-30 改)→ 預覽顯示可覆蓋的提示;按確認入帳 → 跳出覆蓋視窗。按 No → 資料不變;按 Yes → 舊批次 −1 並留原因、新批次寫入、工廠指到新批次、退稅單有撤回紀錄。用 Postman:不帶同意覆蓋的 UID 送 → `Please confirm the overwrite.`;帶錯的 UID,或舊批次已被覆蓋後再送 → `Please upload the files again.`;資料都不變。舊批次有補款、或三種日期已關帳 → 預覽就擋下,直接送 API 也擋下。
   4. 補建(模擬排程還沒替它建單的 BOL):用 SQL 把一張對到的退稅單改成作廢(`Status = 0`)後預覽 → 那張 BOL 標示確認時補建;確認後有一張新的退稅單與工廠層(T2),這批涵蓋它全部工廠的是 400,否則 300。
   5. 凍結:Closing 設 NBCP-E 2026-10-31 → 用 Postman 直接送申報日 2026-10-23 的批次 → 被擋;申報日 2026-11-03、入帳日 2026-11-05 → 可以;申報日 2026-11-03、入帳日 2026-10-30 → 入帳日早於申報日先被擋。
   6. 整批回復:用 Postman 送一個不合法的 CAP#(別家公司)→ 失敗訊息;`C_PM_TaxRefund_Batch`、`C_PM_TaxRefund_BatchLine` 沒有新資料,其他對到的單狀態不變。
   7. 一次上傳兩個批次,其中一個的申報日不填(用 Postman)→ 另一批照常寫入,回應列出失敗那批的原因。
   8. 唯讀 token 呼叫 `Declaration/Confirm` → 401。
   9. 日期不能晚於今天(直接打 API 測,不經過畫面):用 Postman 送一個還沒登錄過的批次,CAP# 都給對,申報日填明天、入帳日填明天 → 失敗訊息「申報日、入帳日不能晚於今天…」;申報日改成今天以前的日期、入帳日仍是明天 → 同樣被擋。`C_PM_TaxRefund_Batch`、`C_PM_TaxRefund_BatchLine` 都沒有這一批的資料,對到的單狀態不變。
   10. 幣別跟申報表不同(直接打 API 測,不經過畫面):用 Postman 送一個還沒登錄過的批次,CAP# 都給對、日期都合法。
       - 已有退稅單:送出前用 SQL 暫時把其中一張對到的退稅單 `Currency` 改成 `USD`(CAPBARBELL(DEV))→ 這個批次回失敗訊息「退稅單幣別(USD)與申報表幣別(RMB)不同,不能對應」;`C_PM_TaxRefund_Batch`、`C_PM_TaxRefund_BatchLine` 沒有這一批的資料,其他對到的單狀態不變。測完改回 `RMB`。
       - 確認時補建:不改 DEV 的工廠發票來測。重跑預覽時的檢查與交易內補建後的比較,呼叫的都是 T6 第 4 點第 8 步的 `CheckDeclarationCurrency`,單元測試在 T6 怎麼測第 14 步(補建會得到 `USD`、申報表是 `RMB` → 代碼 7)。DEV 上只看正常的情況:第 4 步補建出來的那張單 `Currency` 是 `RMB`,批次照常寫入。
       - 第 2 步寫入成功的那一批:批次裡每張單的 `Currency` 都是 `RMB`。
   11. 容許值與底色(確認入帳前,在預覽視窗測;NBCP-E、`RMB` 那一筆參數的容許值是 7):把某一列的實際退稅金額改成比可退税额少 7.01 → 那一列的差異格有底色,批次列的差異也有底色;改成少 7.00 → 都沒有。測完不要確認,關掉視窗。
   12. 部分入帳與第二批:準備兩個批次的測試檔(用 Excel 改報關單號與供货方纳税号,另存 .xls),第一批只含某張 BOL 的甲工廠、第二批只含乙工廠 → 第一批確認後那張單 300、只有甲的工廠層有批次;第二批確認後變 400,BOL 清單視窗顯示「共 2 批」(T3)。再上傳一個含甲工廠的第三批 → 預覽擋「這家工廠已入帳」,用 Postman 直接送 `Declaration/Confirm` → 失敗訊息,資料不變。
   13. 申報表附件(2026-12-30):確認入帳一個批次後,用 CapWebAPI `api/Attachment/List` 查 `ApplicationType=TaxRefundBatch`、`SourceId=批次 UID` → 列出這次的檔案,檔名和 `SourceFileNames` 一致,下載後內容和原檔相同;一次上傳兩個批次時,各批只有自己的檔案。第二層那一批的申報表欄有圖示,點了列出檔案、可下載,沒有刪除。
   14. 附件存不進去(2026-12-30):讓上傳失敗(例如暫時把 `TaxRefund:CapWebApiBaseUrl` 設錯,或 CapWebAPI 白名單還沒有 `.xls`)後確認入帳 → 回 `The declaration files could not be saved as attachments: …`;`C_PM_TaxRefund_Batch`、`C_PM_TaxRefund_BatchLine` 沒有這一批的資料,對到的單狀態不變。測完改回設定。
7. **背景**:使用者收到退稅款才上傳兩張表、補登資料(Phase 5 文件 §三-3;互動雛型)。逐列實際退稅金額、CAP# 輸入、申報日由使用者填、入帳日必填、申報日與入帳日不能晚於今天、差異依 CAP# 歸到 BOL,都照 Steve 確認過的互動雛型 `D:\Claude Cowork\BQL\Payment Mgmt\docs\雛型-退稅入帳登錄.html`(待確認 CheckList 第 51 項)。申報與實際退稅額來自申報表明細,不是工廠發票金額;差異(W − S)才會用到應退稅額。入帳記在 BOL × 工廠、部分已退狀態、明細記下當時的稅籍號碼與工廠,是 Steve 把實際退稅改成 BOL × 工廠時定的做法(T6 背景);明細記下稅籍號碼與工廠,之後廠商主檔改了也查得到當初怎麼對的。

### T8 查詢頁第一、二層:出口月份彙總與各次申報

1. **要做什麼**:做查詢頁的第一、二層:先看每個出口月份的退稅進度,展開月份看它分到的各次申報,再點進 BOL 清單視窗(T3)看單張 BOL。全部從退稅單與工廠層往上加總,不另存彙總表。
2. **改完使用者看到什麼**:
   - 按 GO 後,表格一個出口月份一列(依 Company、年度起訖),最後一列是查詢範圍的合計(例如「2025～2026 合計」);工具列右邊顯示同樣的合計文字。
   - 金額依幣別分開(幣別的顯示照 T3 的共通規則):
     - 這家公司查到的退稅單只有一種幣別時(目前三家都是人民幣):一個月一列,合計列與工具列的合計文字各只有一組,跟互動雛型一樣。
     - 有兩種以上幣別時:同一個月的單一種幣別一列,出口月份旁標幣別;合計列一種幣別一列,文字後面帶幣別(例如人民幣那一列帶 ¥、美元那一列是「2025～2026 合計(USD)」),工具列的合計文字也是一種幣別一組。不同幣別的金額與張數不加在一起。
   - 欄位:出口月份、出口報關數、已退稅報關數、應退稅額(幣別)、已申報金額(幣別)、已退稅額(幣別)、未退稅額(幣別)、差異(幣別)、申報次、最後申報日、最後退稅日。沒有狀態欄。
     - 出口報關數:該月的 BOL 張數(名稱照使用者的用語,算的是退稅單張數,也就是 BOL 數)。點數字打開 BOL 清單視窗,列出該月全部 BOL。
     - 已退稅報關數:該月已退稅(400)的 BOL 張數;部分已退不算。
     - 未退稅額:該月還沒入帳的工廠的應退稅額合計(含部分已退單裡還沒入帳的工廠);已入帳但少收的部分算在差異,不算在未退。
     - 「未退稅額」「差異」欄頭各有一個 Non-Zero 勾選,勾了只列該欄不為 0 的月份;兩個都勾時兩欄都要不為 0。
     - 會計月份對照表還沒有的月份,出口月份旁標「暫用日曆月」(§2.8 #22)。
   - 有申報的月份前面有 ▸,點了在該列下方展開第二層:這個月分到的各次申報,一次一列:申報日、申報年月、申報批次、已申報金額(幣別)、實際退稅日、實際退稅額(幣別)、差異(幣別)、BOL 數、申報表。實際退稅日是這個月分到這一批的工廠中最晚的那一天,不讀批次的入帳日;工廠的實際退稅日改過以後(T12)跟著變(2026-12-30 改)。申報表:有附件的批次顯示圖示,點了列出這批的申報表檔案、可下載,不能刪(T7);作廢的批次不顯示,它的檔案在畫面上看不到,資料仍保留(2026-12-30 加)。批次列的金額是這個月的 BOL 在這一批入帳的工廠合計,只含這一批實際入帳的工廠;BOL 數是這一批涉及的 BOL 張數。這個月有掛在 BOL 的補款時,最後另加一列「補款(掛在 BOL,不分批次)」,只放那些補款的金額;沒有就不出現。點 BOL 數打開 BOL 清單視窗,只列該月這一批的 BOL。第二層的幣別跟著它上面那一列月份的幣別;一個批次裡的單都是同一種幣別(T7)。沒有申報過的月份沒有 ▸;展開裡沒有「尚未申報」列,也沒有「第 N 次」。
   - 同一個批次會出現在好幾個月份底下,各顯示那個月分到的金額,跟 Excel 一樣。
   - 補款(T10):第一層的已退稅額、差異讀的是退稅單的實際退稅額與差異,本來就含補款。第二層申報列的實際退稅額是那個月這一批入帳的工廠的實際退稅額合計,含分到這些工廠的補款,所以有補款時會比批次當初的入帳金額(`C_PM_TaxRefund_Batch.ReceivedAmount`)多出補款;掛在 BOL 的補款只在「補款(掛在 BOL,不分批次)」那一列。實際退稅日、最後退稅日仍是批次入帳日,不是補款日。
   - 底色照 §2.9 第 5 條。容許值與延遲天數用那一列的幣別取;那個幣別還沒設定參數時,那一列不上底色,畫面上方提示「尚未設定退稅參數」並帶出幣別(§2.9)。出口金額(US$)這期先不顯示(§2.8)。
3. **資料範例**(示意,2024 年 1 月有四張單):
   - 單 1:S 2,467.20,一家工廠,批次 202403 001,400,申報退稅額 2,467.20,W 2,467.20,X 0.00。
   - 單 2:S 1,000.00,一家工廠,批次 202403 001,400,申報退稅額 1,000.00,W 999.80,X −0.20。
   - 單 3:S 500.00,100,還沒入帳。
   - 單 4:S 800.00,兩家工廠:甲 300.00 在批次 202403 001 入帳(申報 300.00、W 300.00、X 0.00),乙 500.00 還沒入帳 → 300(部分已退)。
   - 月份列:出口報關數 4、已退稅報關數 2、應退 4,767.20、已申報 3,767.20、已退 3,767.00、未退 1,000.00(單 3 的 500.00 + 單 4 乙的 500.00)、差異 −0.20、申報 1 次。
   - 展開:申報年月 202403、申報批次 001、已申報 3,767.20、實退 3,767.00、差異 −0.20、BOL 3 張。
4. **要改的地方**:
   1. 前提:T3、T7 完成(第二層要有批次資料);DEV 的 `C_PM_AccountingPeriod` 有資料(工作包 B T7)。
   2. 回應類別:`PBSC.CAP.WebApi\Model\TaxRefund\` 新增 `TaxRefundMonthSummaryModel`(會計年、會計月、`IsCalendarMonth`、`Currency`、該月 B/L Date 起訖、BOL 數、已退稅 BOL 數、各金額、申報次數、最後申報日、最後退稅日、`HasOverdue`、`HasLateReceipt`)與 `TaxRefundMonthBatchModel`(會計年、會計月、`Currency`、`BatchUID`、申報年月、申報批次、申報日、實際退稅日、各金額、BOL 數、`HasLateReceipt`)。
   3. 歸月:`C_PM_TaxRefund` JOIN `PO_BOL`,LEFT JOIN `C_PM_AccountingPeriod` ON `BILL_OF_LADING_DATE >= StartDate AND BILL_OF_LADING_DATE < DATEADD(DAY, 1, EndDate)`(分工總表 §2.10 的寫法);對到時用 `PeriodYear`、`PeriodMonth`,對不到時用 `YEAR(BILL_OF_LADING_DATE)`、`MONTH(BILL_OF_LADING_DATE)` 並標 `IsCalendarMonth = 1`。該月的 B/L Date 起訖:對到時是 `StartDate`、`EndDate`,對不到時是那個日曆月的第一天與最後一天;BOL 清單視窗用它查(T3)。
   4. `TaxRefundRepository.GetMonthSummary(exportCompany, yearFrom, yearTo, today)`:條件 `ExportCompany`、`Status <> 0`、歸月後的年在起訖之間,依第 3 步的年、月與退稅單的 `Currency` 分組(同一個月有兩種幣別就回兩列,不同幣別不加在一起):
      - BOL 數 `COUNT(*)`;已退稅 BOL 數 `SUM(CASE WHEN Status = 400 THEN 1 ELSE 0 END)`。
      - 應退 `SUM(RefundAmountExpected)`;已申報 `SUM(ISNULL(DeclaredRefundAmount,0))`;已退 `SUM(ISNULL(ActualRefundAmount,0))`;差異 `SUM(ISNULL(DifferenceAmount,0))`:這三個讀退稅單的彙總欄,已含掛在 BOL 的補款(§2.2)。
      - 未退:工廠層 `BatchUID IS NULL AND Status = 1` 的 `RefundAmountExpected` 加總(含部分已退單裡還沒入帳的工廠)。
      - 申報次數:工廠層 `COUNT(DISTINCT BatchUID)`;最後申報日、最後退稅日:工廠層 `DeclarationDate`、`ActualRefundDate` 的 `MAX`。工廠層的值用子查詢或 `OUTER APPLY` 先依退稅單彙總再 JOIN,不要直接 JOIN 工廠層後再 `SUM` 退稅單的欄位(一張單有幾家工廠就會重複加幾次)。
      - `HasOverdue`、`HasLateReceipt` 用 `MAX(CASE …)` 照 §2.9 第 1、2 條逐家工廠在 SQL 算好,前端只負責上色。
      - 延遲天數不由呼叫端傳入,因為各幣別的參數可以不同:查詢裡依每張退稅單的 `ExportCompany`、`Currency`,用 `OUTER APPLY (SELECT TOP 1 DelayDays FROM C_PM_TaxRefund_Param … ORDER BY EffectiveFrom DESC)` 取今天生效的那一筆,條件與 T3 的 `GetCurrentParam` 相同(出口公司與幣別相同、`Status = 1`、`EffectiveFrom` ≤ `@Today`)。`OUTER APPLY` 放在 `FROM` 子句,不要把子查詢寫進 `MAX(CASE …)` 裡。取不到參數的幣別,這兩個旗標都是 0。
   5. `TaxRefundRepository.GetMonthBatches(exportCompany, periodYear, periodMonth, isCalendarMonth, currency, today)`:同樣的退稅單條件、該月與該幣別(`Currency = @Currency`,前端帶第一層那一列的幣別),JOIN 工廠層 `BatchUID IS NOT NULL` 的列,依工廠層的 `BatchUID` 分組並 JOIN `C_PM_TaxRefund_Batch` 取申報年月、申報批次、申報日;實際退稅日取這組工廠層 `ActualRefundDate` 的 `MAX`(不讀批次的 `ReceivedDate`,T12);金額是工廠層的 `DeclaredRefundAmount`、`ActualRefundAmount`(含分到這家工廠的補款)、`DifferenceAmount` 加總,BOL 數是 `COUNT(DISTINCT BOL_NO)`;依申報日、申報年月、申報批次排序。另回一列「補款(掛在 BOL,不分批次)」:這個月、這個幣別的退稅單在 `C_PM_TaxRefund_Supplement` 中 `VENDOR_NO IS NULL`、`Status = 1` 的 `Amount` 加總(實際退稅額與差異都放這個數,BOL 數是有這種補款的 BOL 張數);加總是 0 就不回這一列。延遲天數的取法同第 4 步。
   6. `TaxRefundService.GetMonthSummary`、`GetMonthBatches`:用伺服器日期當 today,呼叫第 4、5 步。`GetMonthSummary` 的回應除了月份列,另帶今天生效的參數與伺服器今天的日期,寫法同 T3 第 4 點第 5 步的 `List`:查詢結果有幾種幣別就帶幾組(幣別、容許值、延遲天數),各用 `GetCurrentParam(exportCompany, 那個幣別)`(T3)取,查不到的幣別不帶。前端用它算 §2.9 第 3 條(月份列、申報列的差異合計跟那一列幣別的容許值比)與「尚未設定退稅參數」的提示。
   7. Controller:`POST TaxRefund/Summary/Month`、`POST TaxRefund/Summary/MonthBatches`。
   8. 前端:第一層表格加合計列與合計文字(合計在前端加總,依回傳列的 `Currency` 分組,一種幣別一組;只有一種幣別時就只有一組);Non-Zero 勾選在前端篩選,不重查;▸ 展開時查第二層(帶該列的 `Currency`)並插在該列下方;點出口報關數、BOL 數時,把該月的 B/L Date 起訖、該列的 `Currency`(與 `BatchUID`)帶進 BOL 清單視窗。欄名、每列與合計的幣別標示用 T3 的共用函式。第 3 條的底色與「尚未設定退稅參數」的提示,用第 6 步回應帶的各幣別參數,依每一列的 `Currency` 找對應的那一組。拿掉 T3 暫用的月份輸入。
5. **不要做的事**:
   - 不要另建月彙總表;全部從 `C_PM_TaxRefund` 與工廠層往上加總,資料才不會兩邊不一致。
   - 不要把不同幣別的金額加在同一列或同一組合計,也不要換算成同一種幣別再加:月份列、合計列、工具列的合計文字都依 `Currency` 分開。
   - 不要加「尚未申報」列:使用者看進度是看出口月份與申報批次,還沒申報的金額已經在第一層的未退稅額裡。
   - 出口金額不要自己挑來源;由 C 包定(§2.8)。
   - 不要用申報表的出口日期或日曆月歸月;用會計月份(§2.8 #22),對照表沒有的月份才暫用日曆月。
6. **怎麼測**:
   1. 選 NBCP-E、年度 2024～2024 → 月份列與下面 SQL 一致(DEV 的 `C_PM_AccountingPeriod` 有 2024 年的資料時):
      ```sql
      -- CAPBARBELL(DEV)
      SELECT ISNULL(P.PeriodYear, YEAR(B.BILL_OF_LADING_DATE)) AS Y, ISNULL(P.PeriodMonth, MONTH(B.BILL_OF_LADING_DATE)) AS M, T.Currency,
             COUNT(*) AS BOLs, SUM(CASE WHEN T.Status = 400 THEN 1 ELSE 0 END) AS RefundedBOLs,
             SUM(T.RefundAmountExpected) AS Expected, SUM(ISNULL(T.DeclaredRefundAmount,0)) AS Declared,
             SUM(ISNULL(T.ActualRefundAmount,0)) AS Received,
             SUM(ISNULL(F.NotRefunded,0)) AS NotRefunded,
             SUM(ISNULL(T.DifferenceAmount,0)) AS Diff
      FROM   C_PM_TaxRefund T JOIN PO_BOL B ON B.BOL_NO = T.BOL_NO
             LEFT JOIN C_PM_AccountingPeriod P ON B.BILL_OF_LADING_DATE >= P.StartDate AND B.BILL_OF_LADING_DATE < DATEADD(DAY, 1, P.EndDate)
             OUTER APPLY (SELECT SUM(FF.RefundAmountExpected) AS NotRefunded
                          FROM   C_PM_TaxRefund_Factory FF
                          WHERE  FF.TaxRefundUID = T.UID AND FF.BatchUID IS NULL AND FF.Status = 1) F
      WHERE  T.ExportCompany = 'NBCP-E' AND T.Status <> 0
        AND  ISNULL(P.PeriodYear, YEAR(B.BILL_OF_LADING_DATE)) = 2024
      GROUP BY ISNULL(P.PeriodYear, YEAR(B.BILL_OF_LADING_DATE)), ISNULL(P.PeriodMonth, MONTH(B.BILL_OF_LADING_DATE)), T.Currency
      ORDER BY 1, 2, 3;
      ```
      DEV 的單都是 `RMB` 時,這段 SQL 一個月一列,畫面也是一個月一列、欄名帶 ¥。申報次數另外核對:該月退稅單的工廠層 `COUNT(DISTINCT BatchUID)`。
   2. 合計列 = 各月加總;年度 2025～2026 時合計列寫「2025～2026 合計」。只有一種幣別時合計列一列、工具列的合計文字一組。
   3. 會計月份的邊界:挑一張 B/L Date 落在會計月份與日曆月不同的 BOL(例如 2023-12-30,在會計的 2024 年 1 月),確認它算在 2024/01。用 SQL 暫時刪掉某個月份的對照列 → 那個月的單改用日曆月並標「暫用日曆月」;測完改回。
   4. 展開有申報的月份 → 第二層批次列數 = 該月工廠層不同批次數;一個批次出現在兩個月份時,兩邊的已申報金額相加 = 該批次所有已入帳工廠的申報退稅額合計。   5. 點出口報關數 → 視窗筆數 = 該月 BOL 數;點第二層 BOL 數 → 只列那一批。
   6. 勾未退稅額 Non-Zero → 未退為 0 的月份消失;再勾差異 Non-Zero → 只剩兩欄都不為 0 的月份;取消勾選恢復,不重新查詢。
   7. 底色:用 SQL 把某月一張 100 的單的工廠層預計退稅日改成昨天 → 該月份列整列延遲底色;改回後底色消失。
   8. 用 SQL 把一張單改成作廢(`Status = 0`,CAPBARBELL(DEV);或用 T2 怎麼測第 14 步被排程作廢的那一張)→ 那個月的金額與張數都少掉它。
   9. 唯讀 token 呼叫兩支 → 401。
   10. 幣別分開:用 SQL 暫時把某個月一張 100 的單 `Currency` 改成 `USD`(CAPBARBELL(DEV))→ 重新查詢:
       - 那個月變成兩列,各自的報關數與金額與第 1 步 SQL 的兩列相同;欄名不標幣別,每一列的出口月份旁標 ¥ 或 USD。
       - 合計列兩列、工具列的合計文字兩組,各是一種幣別;兩組的應退稅額相加等於改之前的合計(沒有哪一筆被算兩次或漏掉)。
       - 點 USD 那一列的出口報關數 → BOL 清單視窗只有那一張,欄名是「應退稅額(USD)」這種寫法;點 ¥ 那一列 → 沒有那一張。
       - 底色參數依幣別取:NBCP-E 這時沒有 `USD` 的參數 → 把那張 `USD` 單的預計退稅日暫時改成昨天,USD 那一列也沒有延遲底色,畫面上方提示「尚未設定退稅參數:USD」;¥ 那一列照 `RMB` 那一筆參數上底色,不受影響。`Summary/Month` 的回應只帶 `RMB` 一組參數。測完把預計退稅日改回原值。
       - 測完改回 `RMB` → 回到一個月一列、合計一組。
   11. 部分已退與掛在 BOL 的補款(T10 完成後補測):某月有一張部分已退的單 → 已退稅報關數不算它,未退稅額含它還沒入帳那家工廠的應退稅額;它已入帳的工廠只算在那一批的批次列。這個月有一張單有掛在 BOL 的補款 → 第二層最後多一列「補款(掛在 BOL,不分批次)」,金額等於那筆補款;取消後這一列消失。
   12. 延遲底色逐家工廠:一張部分已退的單,用 SQL 把它還沒入帳那家工廠的工廠層預計退稅日改成昨天(CAPBARBELL(DEV))→ 該月份列整列延遲底色;改回後消失。
7. **背景**:第一層的列與合計依幣別分開,是配合幣別依發票(T2)的做法:不同幣別的金額不能相加;目前三家出口公司都是人民幣,畫面與互動雛型相同。Steve 要求查詢頁看起來像大胖子表的 `2015-2024` 頁籤,需要細項再點進去(Phase 5 文件 §2.8、§五-2「結果呈現三層」)。欄位、年度起訖、Non-Zero、展開方式、出口報關數的定義照 Steve 確認過的互動雛型 `D:\Claude Cowork\BQL\Payment Mgmt\docs\雛型-退稅入帳登錄.html`。歸月用會計月份是待確認 CheckList 第 58 項的定案。已退稅報關數不算部分已退、未退稅額算到工廠、第二層的「補款(掛在 BOL,不分批次)」列,照 Steve 逐項確認過的 BOL × 工廠雛型 `D:\Claude Cowork\BQL\Payment Mgmt\docs\雛型-退稅入帳登錄_BOLx工廠_草稿.html`。

### T9 例外處理:作廢申報批次

1. **要做什麼**:提供作廢申報批次(只開放給 `Tax Refund Manager`):那一批的工廠退回未申報,單依剩下的工廠回到 100 或 300,並留撤回紀錄。退稅單沒有手動作廢,BOL 取消時由排程作廢(T2、T11)。
2. **改完使用者看到什麼**:
   - 第二層的申報列多一個 Void Batch,要填原因;只有 `Tax Refund Manager` 看得到。這一批的工廠有有效補款,或這批涉及的 BOL 有掛在 BOL 的有效補款(T10)時會被擋下,提示「這個批次有單還有補款,請先取消補款:{CAP#(工廠、掛在 BOL)}」。
   - 批次作廢後,那一批的工廠回到未申報;單還有別批的工廠已入帳的變成部分已退,否則回到草稿。第二層那一批消失;退稅單明細看得到最近一次撤回的人、時間、原因。同一批次可以重新上傳。
3. **資料範例**(示意):一張 BOL 兩家工廠,甲在批次 202609 001、乙在批次 202610 001 入帳,單是 400。作廢 202609 001 → 甲工廠層的 `BatchUID`、`DeclarationDate`、`DeclaredRefundAmount`、`ActualRefundDate`、`ActualRefundAmount`、`DifferenceAmount` 清空(`ExportDate` 保留);乙不動;單變 300,退稅單的申報、實際、差異只剩乙的;`LastRollbackReason`「CAP# 輸入錯誤」;批次 Status −1,明細保留。再作廢 202610 001 → 單回到 100。
4. **要改的地方**:
   1. 前提:T5(`IsManager()`)、T7 完成。
   2. `TaxRefundService.RollbackRefund(refundUID, batchUID, reason, conn, trans)`:這張單在這一批入帳的工廠,清工廠層的 `BatchUID`、`DeclarationDate`、`DeclaredRefundAmount`、`ActualRefundDate`、`ActualRefundAmount`、`DifferenceAmount`;`ExportDate` 不清(出口日期是事實,不隨批次作廢);別批的工廠不動。再從工廠層重新加總退稅單的 `DeclaredRefundAmount`、`ActualRefundAmount`、`DifferenceAmount`(§2.2),狀態照 §2.3 重定(還有別批的工廠已入帳 → 300,否則 100);撤回紀錄寫在退稅單的 `LastRollbackBy/On/Reason`。只給第 3 步在交易裡呼叫,不開成端點。
   3. `TaxRefundBatchService.VoidBatch(batchUID, reason)`:開頭檢查 `IsManager()`(T5),沒有角色回失敗訊息;原因必填;這一批的工廠有有效補款,或這批涉及的 BOL 有掛在 BOL 的有效補款 → 回失敗訊息「這個批次有單還有補款,請先取消補款:{CAP#(工廠、掛在 BOL)}」,不作廢;批次的申報日、入帳日與這批工廠最早的實際退稅日都 `CheckFrozen`(最早的實際退稅日 2026-12-30 加:T12 改過日期後,同一批的工廠日期可能不同);一個交易內,批次涉及的每張單 `RollbackRefund`,批次 Status −1。明細保留不刪。
      - 有效補款的查法:在 `TaxRefundSupplementRepository`(T1 已建)加 `GetActiveCapNosByBatch(batchUID)`:工廠層 `BatchUID = @BatchUID` 的列,JOIN `C_PM_TaxRefund`(`Status <> 0`)JOIN `PO_BOL` 取 `EXPORT_REFERENCE`;`C_PM_TaxRefund_Supplement`(`Status = 1`)符合「`VENDOR_NO` 是這一批的那家工廠」或「`VENDOR_NO IS NULL`(掛在 BOL)」的,回傳 CAP# 與工廠(掛在 BOL 的標「掛在 BOL」)。補款的新增與取消在 T10 才做,T10 完成前這個查詢一定是空的。
      - 有這一道檢查,走到 `RollbackRefund` 的工廠都沒有有效補款,這張 BOL 也沒有掛在 BOL 的有效補款;退稅單也沒有存補款合計的欄位(§2.2),第 2 步照列的欄位清空、重新加總就夠了。已取消的補款列留著不動。
   4. Controller:`POST TaxRefund/Batch/Void`。
   5. 前端:第二層的 Void Batch(依 `InitialOption` 的 `IsManager` 顯示),原因用輸入對話框;明細顯示撤回紀錄。
5. **不要做的事**:
   - 作廢不要產生分錄,本包不產生任何會計分錄(§2.6)。
   - 不做單張撤回:申報與入帳是整批登錄的,只撤一張會讓批次金額對不起來;登錄錯了作廢整批重新上傳(§2.8 #14)。
   - 不做手動作廢退稅單的按鈕與端點:退稅單只在 BOL 取消時由排程作廢(T11)。
   - 作廢批次不要刪除明細;留著查得到當初上傳了什麼。
   - 作廢批次時不要順手把補款取消掉:補款是另一次收到的款項,取消要留原因、也要照補款日檢查凍結,所以由 `Tax Refund Manager` 先逐筆取消(T10),再作廢批次。
   - 不要只靠前端隱藏按鈕擋權限;作廢批次一定要在 Service 檢查角色(§2.10)。
   - 不要為了檢查角色去改 `WebUserRoleService.cs`、`AuthorizationFilter.cs` 這些共用的檔;用現有的方法就夠。
6. **怎麼測**:
   1. BOL 清單視窗沒有 Void 按鈕;Swagger 沒有 `POST TaxRefund/Void`。
   2. 只有 `Tax Refund User` 的帳號 → 看不到 Void Batch;用那個帳號的 token 以 Postman 直接呼叫 `Batch/Void` → 失敗訊息,資料不變。
   3. 有 `Tax Refund Manager` 的帳號 Void Batch:
      ```sql
      -- CAPBARBELL(DEV)
      SELECT Status FROM C_PM_TaxRefund_Batch WHERE UID = '<批次UID>';
      SELECT COUNT(*) AS Lines FROM C_PM_TaxRefund_BatchLine WHERE BatchUID = '<批次UID>';
      SELECT T.BOL_NO, T.Status, T.DeclaredRefundAmount, T.ActualRefundAmount, T.LastRollbackBy, T.LastRollbackOn, T.LastRollbackReason,
             F.VENDOR_NO, F.BatchUID, F.DeclarationDate, F.ActualRefundAmount AS FactoryActual, F.ExportDate
      FROM   C_PM_TaxRefund T JOIN C_PM_TaxRefund_Factory F ON F.TaxRefundUID = T.UID
      WHERE  T.BOL_NO IN ('<原本在批次裡的BOL_NO>')
      ORDER BY T.BOL_NO, F.VENDOR_NO;
      ```
      → 批次 −1、明細列數不變;原本在這批的工廠 `BatchUID` 等欄位是 NULL、`ExportDate` 還在;別批的工廠不變;只有這批工廠的單回到 100,還有別批工廠的單是 300,退稅單的申報、實際金額等於剩下已入帳工廠的加總;撤回紀錄有值。
   4. 同批次重新上傳 → 預覽不再顯示「已存在」,可以再確認入帳。
   5. 凍結:Closing 設 2026-10-31 → 以 Postman 直接對申報日 2026-10-23 的批次呼叫 `Batch/Void` → 被擋。
   6. 不該變的:只有 `Tax Refund User` 的帳號仍可查詢、重算、上傳申報表與確認入帳。
   7. 有效補款擋作廢批次(T10 完成後補測,步驟在 T10 怎麼測第 8、10 步):這批的工廠有有效補款 → `Batch/Void` 回失敗訊息,訊息裡有那張單的 CAP# 與工廠,批次與單的狀態不變;一張 BOL 有掛在 BOL 的有效補款 → 它的每一個批次都作廢不了;把補款都取消後再作廢 → 成功。
   8. 部分作廢(T7 怎麼測第 12 步那張分兩批入帳的單):作廢第一批 → 那張單 300,第二批的工廠不變;再作廢第二批 → 100。
7. **背景**:退稅單不做手動作廢,是 Steve 定的做法:手動作廢源自早期設計稿,它把大胖子表一筆內銷庫存轉倉(從頭就沒有退稅與工廠發票)當成「貨轉內銷、不退稅」的實例,兩個會計參考檔裡沒有其他這種資料;退稅單只在 BOL 取消時由排程作廢(T11)。原本的「不退稅轉內銷」狀態也已拿掉。批次整批作廢取代單張撤回,是照 demo 模型(申報與入帳一次登錄)的結果(§2.8 #14)。權限用 PBSC 的角色,是因為功能搬到 PBSC(架構調整結論 §1 第 9 條)。作廢批次只退那一批的工廠、掛在 BOL 的補款擋住這張 BOL 的所有批次,是 Steve 把實際退稅改成 BOL × 工廠時定的做法。

### T10 少收後補款:新增、取消補款

1. **要做什麼**:有工廠已入帳的單(300、400),稅局之後又補退款項時,在退稅單底下登錄補款;系統把金額分給實退少於應退的已入帳工廠,超過的掛在 BOL,實際退稅額與差異跟著重算;登錄錯了由 `Tax Refund Manager` 整筆取消。不重新上傳申報表,也不動原批次。
2. **改完使用者看到什麼**:
   - BOL 清單視窗的「補款(幣別)」欄(在實際退稅額與差異之間;幣別的顯示照 T3 的共通規則,補款的幣別就是所屬退稅單的 `Currency`):有工廠已入帳的單(部分已退、已退稅),有有效補款時顯示補款合計,沒有時顯示「補登」;沒有工廠入帳的單空白。點了開補款視窗。BOL 展開表(T3)的「其中補款」是分到那家工廠的有效補款;掛在 BOL 的補款在展開表最後一列。
   - 補款視窗:
     - 標題「補款 — CAP# CA38-301(狀態,N 個批次)」。
     - 上方一排數字:應退稅額(部分已退時另顯示已入帳工廠的合計)、批次入帳合計(已入帳工廠名下明細的實際退稅金額加總)、補款合計、實際退稅額、差異(超過容許值有底色,§2.9 第 3 條;容許值依這張單的出口公司與幣別取,查不到參數時不上底色)。
     - 清單欄位:補款編號、補款日、補款金額(幣別)、分配(例如「HBDW:0.65、HBTX:0.20、BOL:0.15」)、說明、登錄者、狀態。狀態是「有效」或「已取消:{原因}」;已取消的列留在清單,整列變灰、金額與分配加刪除線。一筆都沒有時顯示「還沒有補款」。
     - 清單下方是「新增補款」按鈕。按了跳出視窗:補款日(日期選擇器)、金額、說明(三個都必填);填了金額,系統列出建議的分配:已入帳、實退(含已分到的補款)少於應退的工廠,依差額由大到小(差額相同照工廠代號)逐家補到差額為止,剩下的一列「BOL(超過各工廠差額)」標紅。每一列顯示工廠、應退稅額、實際退稅額、差異、分配金額(可以改)與「刪除」;下方顯示「各列合計 {合計}」,等於補款金額時標「=補款金額」,不等時標「與補款金額差 {差額}」,有掛在 BOL 的金額時另標「補款超過各工廠差額 {金額},掛在 BOL」。改補款金額會重新產生建議分配(改過的分配被蓋掉)。按「儲存」或「取消」。
   - 儲存時依序檢查,不通過就提示、不寫入:
     - 補款日沒填或不是日期 →「請填補款日(yyyy-mm-dd)」。
     - 補款日晚於今天 →「補款日不能晚於今天(yyyy-mm-dd)」(括號裡帶出今天的日期;等於今天可以)。「今天」用伺服器日期,不用瀏覽器時間(§2.9)。
     - 金額不大於 0 →「補款金額要大於 0」。金額不設上限(見下面「補超過少收的差額」那一條)。
     - 說明沒填 →「請填說明(例如稅局補件的文號或原因)」。
     - 有分配金額不是數字或小於 0 →「分配金額要是 0 以上的數字」。
     - 各列合計不等於補款金額 →「各列合計 {合計} 要等於補款金額 {金額}」。
     - 補款日在分到的工廠入帳日當天或以前 →「補款日要在分到的工廠入帳日以後:{工廠(入帳日)、…}」;掛在 BOL 的列比 BOL 的最後實際退稅日,顯示成「BOL(日期)」。
     - 補款日在退稅關帳日當天或以前 →「已關帳到 yyyy-MM-dd…」(T5 的訊息)。原批次的月份已經關帳不影響,只看補款日。
   - 儲存成功:提示「已新增補款 1.00(HBDW 0.65、HBTX 0.20、BOL 0.15):實際退稅額 {實際退稅額}、差異 {差異}」;清單多一筆「有效」;補款視窗上方、BOL 清單視窗與展開表、查詢頁第一、二層的實際退稅額與差異都更新。各工廠的實際退稅日不變,仍是批次入帳日。0 元的分配列不寫入。
   - 補超過少收的差額:不擋,照樣新增成功,超過的部分掛在 BOL。差異變成正數,超過容許值時,補款視窗上方、BOL 清單視窗的差異那一格與查詢頁第一、二層照 §2.9 上底色。補款照實際收到的金額登錄,金額合不合理由使用者看差異與底色判斷,系統不替他擋。
   - 取消:有效的那一筆在狀態欄有「取消」,只有 `Tax Refund Manager` 看得到;整筆(同一個補款編號的各列)一起取消。點了在那一格輸入原因再按「確定」;原因沒填 →「取消補款要填原因」。取消後提示「已取消補款編號 {編號}({金額},各工廠一起取消)」,實際退稅額與差異扣回去。
   - 補款不能修改;登錄錯了,取消後重新新增。
   - 退稅單明細頁(T4)多一個補款區塊,列出這張單的補款(欄位同補款視窗的清單,含已取消的),唯讀;新增與取消都在補款視窗做。
   - 沒有補款的單不受影響,差異留在退稅單。
3. **資料範例**(示意):
   - 新增前:一張 400 的單,四家工廠都已入帳;HBDW 差異 −0.65、HBTX 差異 −0.20,另兩家差異 0.00;補款表沒有它的資料。
   - 新增補款(補款日 2026-11-10、金額 1.00、說明「稅局補件後補退」)→ 建議分配 HBDW 0.65、HBTX 0.20、BOL 0.15:
     - `C_PM_TaxRefund_Supplement` 多三列,`SupplementNo` 都是 1、`ReceivedDate` 都是 2026-11-10、`Status` 都是 1:`VENDOR_NO` HBDW `Amount` 0.65、HBTX 0.20、NULL 0.15。
     - 工廠層 HBDW、HBTX 的 `ActualRefundAmount` 各加 0.65、0.20,`DifferenceAmount` 都變 0.00;退稅單 `ActualRefundAmount` 多 1.00、`DifferenceAmount` 從 −0.85 變 +0.15。各工廠的 `ActualRefundDate` 不變,`Status` 仍是 400。
     - 批次 `ReceivedAmount`、申報明細的 `ActualRefundAmount` 都不變。
   - 取消補款編號 1(原因「金額登錯」):三列 `Status` 都是 0、`CancelReason` 都是「金額登錯」;工廠層與退稅單回到新增前的值。
   - 使用者改分配:同一筆補款,把 HBDW 改成 0.80、刪掉 BOL 那一列 → 各列合計 1.00 = 補款金額,可以儲存;HBDW 差異 +0.15。
4. **要改的地方**:
   1. 前提:T5(`IsManager()`、`CheckFrozen`)、T7(確認入帳)、T9(作廢批次,含有效補款的擋法)完成。`C_PM_TaxRefund_Supplement`、資料類別與 `TaxRefundSupplementRepository` 的基本方法(依 UID 取一筆、新增、依 UID 更新)T1 已建。
   2. 回應類別:`PBSC.CAP.WebApi\Model\TaxRefund\` 新增 `TaxRefundSupplementModel`(一個補款編號一筆:補款編號、補款日、金額(各列加總)、分配清單(工廠或 NULL、金額)、說明、登錄者(`CreatedBy`)、`Status`、取消原因、取消的人與時間(`ModifiedBy`、`ModifiedOn`,只有已取消的才帶))、`TaxRefundSupplementListModel`(退稅單 UID、CAP#、狀態、批次數、`Currency`(退稅單的幣別,補款視窗的金額用它標幣別)、`DiffTolerance`(差異容許值,第 6 步;查不到參數時是 NULL)、應退稅額、已入帳工廠的應退稅額合計、批次入帳合計、補款合計、實際退稅額、差異、已入帳工廠清單(工廠、入帳日、應退稅額、實際退稅額、差異)、BOL 最後實際退稅日、`CanAdd`、補款清單)與 `TaxRefundSupplementAllocationModel`(工廠或 NULL、金額)。
   3. `TaxRefundSupplementRepository.GetByRefund(refundUID)`:這張退稅單的全部補款列,含已取消的;依補款編號、`VENDOR_NO` 排序(NULL 排最後)。Service 依補款編號組成一筆一筆。
   4. `TaxRefundRepository.RecalculateActualRefund(refundUID, conn, trans)`:從申報明細與補款表重新加總,兩句 UPDATE(共通欄位 `ModifiedBy`、`ModifiedOn` 照其他更新方法的寫法一併寫)。新增與取消共用,都在各自的交易裡呼叫:
      ```sql
      -- 1. 工廠層:名下明細 + 分到這家工廠的有效補款
      UPDATE F
      SET    F.ActualRefundAmount = L.LineActual + ISNULL(S.SuppAmount, 0),
             F.DifferenceAmount   = L.LineActual + ISNULL(S.SuppAmount, 0) - F.RefundAmountExpected
      FROM   C_PM_TaxRefund_Factory F
             JOIN C_PM_TaxRefund T ON T.UID = F.TaxRefundUID
             CROSS APPLY (SELECT SUM(BL.ActualRefundAmount) AS LineActual
                          FROM   C_PM_TaxRefund_BatchLine BL
                          WHERE  BL.BatchUID = F.BatchUID AND BL.BOL_NO = T.BOL_NO AND BL.VENDOR_NO = F.VENDOR_NO) L
             CROSS APPLY (SELECT SUM(SP.Amount) AS SuppAmount
                          FROM   C_PM_TaxRefund_Supplement SP
                          WHERE  SP.TaxRefundUID = F.TaxRefundUID AND SP.VENDOR_NO = F.VENDOR_NO AND SP.Status = 1) S
      WHERE  F.TaxRefundUID = @RefundUID AND F.BatchUID IS NOT NULL;

      -- 2. 退稅單:已入帳工廠加總 + 掛在 BOL 的有效補款
      UPDATE T
      SET    T.ActualRefundAmount = X.FactoryActual + ISNULL(S.SuppAmount, 0),
             T.DifferenceAmount   = X.FactoryActual + ISNULL(S.SuppAmount, 0) - X.FactoryExpected
      FROM   C_PM_TaxRefund T
             CROSS APPLY (SELECT SUM(F.ActualRefundAmount) AS FactoryActual, SUM(F.RefundAmountExpected) AS FactoryExpected
                          FROM   C_PM_TaxRefund_Factory F
                          WHERE  F.TaxRefundUID = T.UID AND F.BatchUID IS NOT NULL) X
             CROSS APPLY (SELECT SUM(SP.Amount) AS SuppAmount
                          FROM   C_PM_TaxRefund_Supplement SP
                          WHERE  SP.TaxRefundUID = T.UID AND SP.VENDOR_NO IS NULL AND SP.Status = 1) S
      WHERE  T.UID = @RefundUID AND T.Status IN (300, 400);
      ```
      沒有有效補款時 `SuppAmount` 是 NULL、當 0,實際退稅額回到明細加總。`SUM` 遇到任一家已入帳工廠的應退稅額是 NULL 時不會變成 NULL,所以第 2 句的 `DifferenceAmount` 要另外處理:任一家已入帳工廠的 `RefundAmountExpected` 是 NULL 時存 NULL(§2.2)。補款合計與最近補款日不寫回退稅單(§2.2)。
   5. 建議分配:`TaxRefundService.AllocateSupplement(refundUID, amount)` → 分配清單,只算不寫;端點 `POST TaxRefund/Supplement/Allocate`(名稱由 Will 決定)。規則:對象是已入帳、實際退稅額(含已分到的有效補款)少於應退稅額的工廠;依差額由大到小(相同照工廠代號)排,每家分到差額為止;分完還有剩的,加一列 `VENDOR_NO` NULL(掛在 BOL)。前端只顯示建議與讓使用者改,分配規則不寫在前端。
   6. `TaxRefundService.GetSupplements(refundUID)` → `TaxRefundSupplementListModel`:退稅單欄位、已入帳工廠清單加第 3 步組好的補款清單。批次入帳合計 = 已入帳工廠名下明細的實際退稅金額加總;補款合計 = 有效補款列的金額加總(沒有就是 0);`CanAdd` = 有工廠已入帳(退稅單是 300 或 400);`DiffTolerance` 用 `GetCurrentParam(退稅單的 ExportCompany, 退稅單的 Currency)`(T3)取那一筆的容許值,查不到是 NULL,補款視窗上方的差異就不上底色。
   7. `TaxRefundService.AddSupplement(refundUID, receivedDate, amount, remark, allocations)`:`Tax Refund User` 就能做,不檢查 `IsManager()`。依序檢查,不通過回失敗訊息、不寫入:
      1. 退稅單沒有工廠已入帳 →「有工廠已入帳的單才能登錄補款」。
      2. 補款日沒給 →「請填補款日(yyyy-mm-dd)」。
      3. 補款日 > 伺服器今天的日期 →「補款日不能晚於今天({今天})」。等於今天可以;今天由後端自己取伺服器日期,不採用前端送來的值(§2.9)。
      4. 金額四捨五入到小數 2 位(§2.4 的寫法)後不大於 0 →「補款金額要大於 0」。金額沒有上限,不要拿它跟少收的差額比:補超過時不擋,超過的掛在 BOL(§2.8)。
      5. 說明去掉頭尾空白後是空的 →「請填說明(例如稅局補件的文號或原因)」。
      6. 有列的金額不是 0 以上 →「分配金額要是 0 以上的數字」;分配列的工廠不是這張單已入帳的工廠(NULL 除外)→ 失敗訊息(用字由 Will 決定)。
      7. 分配各列四捨五入後的合計不等於補款金額 →「各列合計 {合計} 要等於補款金額 {金額}」。
      8. 金額大於 0 的各列:補款日 ≤ 那家工廠的 `ActualRefundDate`(掛在 BOL 的列比 BOL 最後實際退稅日,也就是工廠層 `ActualRefundDate` 的最大值)→「補款日要在分到的工廠入帳日以後:{工廠(入帳日)、…}」。當天也擋。
      9. `CheckFrozen(退稅單的 ExportCompany, 補款日)`(§2.7)。
      
      都通過後,一個交易(§2.10):取這張退稅單目前最大的 `SupplementNo` + 1 當補款編號 → 金額大於 0 的分配列各新增一列(`TaxRefundUID` 是這張退稅單的 UID;`VENDOR_NO` 是那家工廠或 NULL;補款日、說明、`Status` 1 各列相同;`Remark` 的參數指定 `DbType.String`)→ 第 4 步 `RecalculateActualRefund` → Commit。回應帶補款編號、分配、重算後的補款合計、實際退稅額、差異,給畫面顯示成功訊息。
   8. `TaxRefundService.CancelSupplement(refundUID, supplementNo, reason)`:依序檢查,不通過回失敗訊息、不寫入:
      1. `TaxRefundCloseService.IsManager()`(T5)不是 → 失敗訊息。
      2. 原因去掉頭尾空白後是空的 →「取消補款要填原因」。
      3. 這個補款編號找不到,或 `Status` 已經是 0 →「這筆補款已經取消」。
      4. `CheckFrozen(退稅單的 ExportCompany, 這個補款編號的 ReceivedDate)`(§2.7)。
      
      都通過後,一個交易:這個補款編號的各列 `Status` 改 0、寫 `CancelReason`(參數指定 `DbType.String`)與 `ModifiedBy`、`ModifiedOn` → 第 4 步 `RecalculateActualRefund` → Commit。補款列不刪。
   9. 既有查詢補值:
      - T3 的 `TaxRefundRepository.GetList` 回應加補款合計 `SupplementTotal`、最近補款日 `LatestSupplementDate`(BOL 清單視窗的補款欄用),工廠層清單每家加分到的有效補款合計(展開表「其中補款」),另帶掛在 BOL 的有效補款合計(展開表最後一列)。這些不是退稅單的欄位,查詢時算:LEFT JOIN 一個先依 `TaxRefundUID`(工廠的再加 `VENDOR_NO`)分組的子查詢(`C_PM_TaxRefund_Supplement` 中 `Status = 1` 的 `SUM(Amount)`、`MAX(ReceivedDate)`)。沒有有效補款的單值都是 NULL,畫面當成沒有補款。
      - T4 的 `TaxRefundService.GetDetail` 回應加第 3 步的補款清單,補款合計與最近補款日用清單裡有效的列算(加總、取最大的補款日)。
   10. Controller:`POST TaxRefund/Supplement/List`、`POST TaxRefund/Supplement/Allocate`、`POST TaxRefund/Supplement/Add`、`POST TaxRefund/Supplement/Cancel`。寫法與其他端點相同(§2.10),都不標 `[ReadOnlyAllowed]`。
   11. 前端:
       - BOL 清單視窗的「補款(幣別)」欄:狀態 300、400 的列是連結,`SupplementTotal` 有值顯示金額、沒有值顯示「補登」;其他狀態空白。點了呼叫 `Supplement/List` 開補款視窗。
       - 補款視窗照第 2 點:上方差異的底色用 `Supplement/List` 回應的 `DiffTolerance` 算(NULL 就不上底色);「新增補款」按鈕依 `CanAdd` 顯示,按了跳出新增視窗;填補款金額時呼叫 `Supplement/Allocate` 帶出建議分配,使用者可以改金額、刪列(不能加回刪掉的工廠或加別的工廠);「取消」依 `InitialOption` 的 `IsManager`(T5)顯示。補款日、金額、說明的必填、格式、不能晚於今天、分配金額與合計先在前端做(順序與訊息同第 7 步的 2～7);「不能晚於今天」用 API 回傳的伺服器日期比(`InitialOption` 或 `List` 的回應,T1、T3),不用瀏覽器時間。其他一律以後端回的訊息為準。說明與取消原因的輸入框限 500 字。
       - 「儲存」與取消的「確定」照防重複提交規範(§2.10)。
       - 新增或取消成功後,重新查補款視窗、BOL 清單視窗與查詢頁第一、二層(金額都會變)。
       - 退稅單明細頁(T4)加補款區塊,用 `GetDetail` 回傳的補款清單,唯讀。
5. **不要做的事**:
   - 不要改原批次與申報明細的金額(`C_PM_TaxRefund_Batch.ReceivedAmount`、`C_PM_TaxRefund_BatchLine.ActualRefundAmount`):補款是另一次收到的款項,原批次記的是當次入帳;改了,「各列實際退稅金額合計 = 批次入帳金額」就對不起來,原批次的月份若已關帳也不該再動。
   - 不要把實際退稅日(`ActualRefundDate`)改成補款日:報表 V 欄是批次入帳日(§5),延遲底色(§2.9 第 2 條)也看它;補款日只記在補款列。
   - 不要用「原值加減這次金額」更新退稅單:一律照第 4 步重新加總,兩個人同時登錄或中途失敗時,退稅單的數字才不會跟補款表對不起來。
   - 不要在退稅單另存補款合計、最近補款日,也不要在補款表另存 BOL、出口公司:這四個值都能從補款列加總或用 `TaxRefundUID` 串回退稅單取得(§2.2),多存一份就多一處要同步,兩邊可能對不起來。
   - 不要替補款金額設上限,也不要因為補款後差異變成正數就擋下:補款照實際收到的金額登錄,超過容許值時由差異的底色提醒使用者(§2.8、§2.9 第 3 條)。
   - 「不能晚於今天」不要用瀏覽器時間或前端送來的日期判斷;後端用伺服器日期(§2.9)。
   - 不要做修改補款的功能,也不要刪除補款列:取消後留著,才查得到誰登過什麼、為什麼取消。
   - 新增補款不要檢查 `Tax Refund Manager`:收到補退款就登錄是日常作業;只有取消要 Manager。
   - 補款日、金額、權限、凍結不要只在前端檢查;直接打 API 也要被擋(§2.10)。
   - 凍結不要用原批次的申報日或入帳日檢查補款:那樣原批次的月份一關帳,之後收到的補款就登不進去(§2.7)。
   - 補款不產生會計分錄(§2.6)。
   - 分配時不要讓使用者加回已刪掉的工廠或加別的工廠,也不做「重新自動分配」按鈕:改補款金額就會重新產生建議分配。
   - 0 元的分配列不要寫入補款表。
   - 分配規則不要寫在前端:建議分配由後端算(第 4 點第 5 步),前端只顯示與讓使用者改。
6. **怎麼測**:
   1. 準備:挑一張至少兩家工廠已入帳的單,所屬批次的申報日、入帳日都晚於 NBCP-E 目前的關帳日(例如 T7 怎麼測第 5 步申報日 2026-11-03、入帳日 2026-11-05 的那一批;確認入帳前把其中兩家工廠各一列的實際退稅金額減 0.65、0.20,下面稱甲、乙;已經被作廢就重新上傳確認一次)。記下新增補款前工廠層與退稅單的實際退稅額與差異。開 BOL 清單視窗 → 這張單的「補款(幣別)」欄(DEV 的單是 `RMB`,欄名帶 ¥)顯示「補登」,100 的單這一欄空白。點「補登」→ 補款視窗的批次入帳合計 = 實際退稅額、補款合計 0.00,清單顯示「還沒有補款」。
   2. 欄位檢查,每一項都不寫入:按「新增補款」,補款日空白按「儲存」→「請填補款日(yyyy-mm-dd)」;補款日填明天的日期、金額 0.50、說明有填 →「補款日不能晚於今天(今天的日期)」;補款日 2026-11-10、金額 0 →「補款金額要大於 0」;金額 0.50、說明空白 →「請填說明…」;把某一列分配改成 −1 →「分配金額要是 0 以上的數字」;把某一列分配改掉讓合計不等於補款金額 →「各列合計 … 要等於補款金額 …」;補款日 2026-11-05(等於入帳日)→「補款日要在分到的工廠入帳日以後:甲(2026-11-05)、…」。再用 Postman 直接呼叫 `Supplement/Add`:補款日 2026-11-04 → 失敗訊息;補款日是明天 → 失敗訊息「補款日不能晚於今天…」;金額 −1 → 失敗訊息;分配列帶一家沒入帳或不在這張 BOL 的工廠 → 失敗訊息。`C_PM_TaxRefund_Supplement` 都沒有新資料。
   3. 建議分配與新增:用只有 `Tax Refund User` 的帳號,補款日 2026-11-10、金額 1.00、說明「稅局補件後補退」→ 建議分配是甲 0.65、乙 0.20、BOL 0.15(BOL 那一列標紅,下方標「補款超過各工廠差額 0.15,掛在 BOL」);儲存 → 成功,提示帶出分配;清單多一筆「有效」、補款編號 1、登錄者是這個帳號;補款合計 1.00,甲、乙的差異變 0.00,退稅單的實際退稅額比第 1 步多 1.00;BOL 展開表甲、乙的「其中補款」是 0.65、0.20,最後一列「補款(掛在 BOL…)」0.15;各工廠的實際退稅日不變。
   4. 改分配:再新增一筆,補款日 2026-11-17、金額 0.10 → 建議分配只有 BOL 0.10(甲、乙已沒有差額);把 BOL 那一列刪掉 → 合計 0 不等於 0.10,不能儲存;重新填金額 0.10 讓建議分配回來 → 儲存 → 補款編號 2,補款合計 1.10。查詢頁第一層那個月的已退稅額、差異都比新增補款前多 1.10;第二層這一批的實際退稅額多 0.85(分到甲、乙的),「補款(掛在 BOL,不分批次)」列是 0.25;實際退稅日、最後退稅日不變。
   5. 核對:
      ```sql
      -- CAPBARBELL(DEV)
      SELECT SupplementNo, VENDOR_NO, ReceivedDate, Amount, Remark, Status, CancelReason, CreatedBy, ModifiedBy, ModifiedOn
      FROM   C_PM_TaxRefund_Supplement
      WHERE  TaxRefundUID = '<退稅單UID>'
      ORDER BY SupplementNo, VENDOR_NO;

      -- 有效補款合計與最近補款日:直接從補款表加總
      SELECT SUM(Amount) AS SuppAmount, MAX(ReceivedDate) AS LastDate
      FROM   C_PM_TaxRefund_Supplement
      WHERE  TaxRefundUID = '<退稅單UID>' AND Status = 1;

      SELECT T.BOL_NO, T.Status, T.ActualRefundAmount, T.DifferenceAmount, F.VENDOR_NO, F.ActualRefundDate, F.ActualRefundAmount AS FactoryActual, F.DifferenceAmount AS FactoryDiff
      FROM   C_PM_TaxRefund T JOIN C_PM_TaxRefund_Factory F ON F.TaxRefundUID = T.UID
      WHERE  T.UID = '<退稅單UID>'
      ORDER BY F.VENDOR_NO;

      -- 已入帳的工廠:實際退稅額、差異要等於名下明細 + 分到的有效補款(應為 0 列)
      SELECT T.BOL_NO, F.VENDOR_NO, F.ActualRefundAmount, F.DifferenceAmount, L.LineActual, S.SuppAmount
      FROM   C_PM_TaxRefund_Factory F
             JOIN C_PM_TaxRefund T ON T.UID = F.TaxRefundUID
             CROSS APPLY (SELECT SUM(BL.ActualRefundAmount) AS LineActual
                          FROM   C_PM_TaxRefund_BatchLine BL
                          WHERE  BL.BatchUID = F.BatchUID AND BL.BOL_NO = T.BOL_NO AND BL.VENDOR_NO = F.VENDOR_NO) L
             CROSS APPLY (SELECT SUM(SP.Amount) AS SuppAmount
                          FROM   C_PM_TaxRefund_Supplement SP
                          WHERE  SP.TaxRefundUID = F.TaxRefundUID AND SP.VENDOR_NO = F.VENDOR_NO AND SP.Status = 1) S
      WHERE  F.BatchUID IS NOT NULL AND T.Status IN (300, 400)
        AND  (   F.ActualRefundAmount <> L.LineActual + ISNULL(S.SuppAmount, 0)
              OR F.DifferenceAmount <> F.ActualRefundAmount - F.RefundAmountExpected);

      -- 退稅單:實際退稅額要等於已入帳工廠加總 + 掛在 BOL 的有效補款(應為 0 列)
      SELECT T.BOL_NO, T.ActualRefundAmount, X.FactoryActual, S.SuppAmount
      FROM   C_PM_TaxRefund T
             CROSS APPLY (SELECT SUM(F.ActualRefundAmount) AS FactoryActual
                          FROM   C_PM_TaxRefund_Factory F
                          WHERE  F.TaxRefundUID = T.UID AND F.BatchUID IS NOT NULL) X
             CROSS APPLY (SELECT SUM(SP.Amount) AS SuppAmount
                          FROM   C_PM_TaxRefund_Supplement SP
                          WHERE  SP.TaxRefundUID = T.UID AND SP.VENDOR_NO IS NULL AND SP.Status = 1) S
      WHERE  T.Status IN (300, 400)
        AND  T.ActualRefundAmount <> X.FactoryActual + ISNULL(S.SuppAmount, 0);

      -- 補款表與退稅單的欄位:補款表沒有 BOL、出口公司;退稅單沒有補款合計、最近補款日
      SELECT TABLE_NAME, COLUMN_NAME
      FROM   INFORMATION_SCHEMA.COLUMNS
      WHERE  TABLE_NAME IN ('C_PM_TaxRefund_Supplement', 'C_PM_TaxRefund')
      ORDER BY TABLE_NAME, ORDINAL_POSITION;
      ```
      → 第一段四列:編號 1 三列(甲 0.65、乙 0.20、NULL 0.15)、編號 2 一列(NULL 0.10),`Status` 都是 1,同一個編號的補款日與說明相同,`Remark` 是中文不是問號,沒有 0 元的列;第二段 `SuppAmount` 1.10、`LastDate` 2026-11-17,與補款視窗、BOL 清單視窗顯示的補款合計相同;第三段各工廠的 `ActualRefundDate` 仍是 2026-11-05,甲、乙的實際退稅額各多 0.65、0.20,退稅單多 1.10;第四、五段 0 列;第六段 `C_PM_TaxRefund_Supplement` 只有共通欄位加 `TaxRefundUID`、`SupplementNo`、`VENDOR_NO`、`ReceivedDate`、`Amount`、`Remark`、`Status`、`CancelReason`,`C_PM_TaxRefund` 的欄位與 §2.2 相同。另查那一批的 `C_PM_TaxRefund_Batch.ReceivedAmount` 與新增補款前相同。
   6. 權限:只有 `Tax Refund User` 的帳號 → 補款視窗看不到「取消」;用那個帳號的 token 以 Postman 直接呼叫 `Supplement/Cancel` → 失敗訊息,資料不變。
   7. 取消:用有 `Tax Refund Manager` 的帳號,對補款編號 1 點「取消」,原因空白按「確定」→「取消補款要填原因」;填「金額登錯」→ 提示「已取消補款編號 1(1.00,各工廠一起取消)」,那一筆變「已取消:金額登錯」、仍在清單;第 5 步第一段 SQL 編號 1 的三列 `Status` 都是 0;補款合計回到 0.10,甲、乙的差異回到 −0.65、−0.20;第 5 步第二段 SQL 的 `LastDate` 是 2026-11-17。以 Postman 對同一個編號再呼叫一次 `Supplement/Cancel` →「這筆補款已經取消」。再跑第 5 步第四、五段 SQL → 0 列。
   8. 作廢批次被擋(T9):再新增一筆補款日 2026-11-10、金額 0.50(建議分配只有甲 0.50)→ 補款編號 3。這張單有編號 2(掛在 BOL)與編號 3(甲)兩筆有效補款 → 對這一批 Void Batch → 失敗訊息「這個批次有單還有補款,請先取消補款」,帶出這張單的 CAP#、甲與「掛在 BOL」;批次仍是 1、單的狀態不變。
   9. 凍結(直接打 API 測):用有 `Tax Refund Manager` 的帳號把 NBCP-E 的關帳日設到 2026-11-12 →
      - `Supplement/Add` 補款日 2026-11-11 → 被擋「已關帳到 2026-11-12…」。
      - `Supplement/Cancel` 取消補款編號 3(補款日 2026-11-10)→ 被擋。
      - `Supplement/Add` 補款日 2026-11-13、金額 0.20 → 成功(這張單的批次入帳日 2026-11-05 已在關帳日以前,仍然可以,因為只看補款日)。
      
      測完用 SQL 刪掉這一步新增的那一列關帳(`C_PM_Close` 中 NBCP-E、`ClosingDate` 2026-11-12 的那一列;CAPBARBELL(DEV)),讓關帳日回到原本的值。`C_PM_Close` 沒有狀態欄(§2.2),測試用的關帳列只能刪掉;這是測試資料的清理,程式沒有刪除關帳的功能。
   10. 全部取消後可以作廢批次:把剩下的有效補款都取消 → 第 5 步第二段 SQL 的 `SuppAmount`、`LastDate` 是 NULL,工廠層與退稅單的實際退稅額與差異回到第 1 步記下的值,BOL 清單視窗的補款欄回到「補登」。再對批次 Void Batch → 成功(T9)。
   11. 沒有工廠入帳的單(100):以 Postman 直接呼叫 `Supplement/Add` →「有工廠已入帳的單才能登錄補款」。部分已退(300)的單:可以新增,建議分配只列已入帳的工廠,沒入帳的工廠不出現;用 Postman 把補款分給沒入帳的工廠 → 失敗訊息。唯讀 token 呼叫四支 → 401。
   12. 不該變的:沒有補款的單,實際退稅額與差異不變,T7 怎麼測第 2 步最後兩段 SQL 對它們仍是 0 列;申報明細的 `ActualRefundAmount`、批次的 `ReceivedAmount` 沒有因為補款而改變;上傳申報表、確認入帳照常。
   13. 補超過少收的差額:另挑一張 400 的單(入帳日早於今天、沒關帳;沒有就把第 10 步作廢的批次重新上傳確認一次)。記下它當下的差異與容許值(Tax Refund Setting 裡這張單的幣別今天生效的那一筆;DEV 的單是 `RMB`),新增一筆補款,補款日用入帳日之後、今天以前的日期,金額 = 容許值 − 當下的差異 + 0.01(例如容許值 7、差異 −0.65,就登 7.66)→ 照樣新增成功,不被擋,超過各工廠差額的部分掛在 BOL;差異變成容許值 + 0.01(正數),補款視窗上方、BOL 清單視窗的差異那一格有底色;第 5 步第四、五段 SQL 仍是 0 列。取消這一筆,改登剛好讓差異等於容許值的金額(同例是 7.65)→ 新增成功,沒有底色。測完把這一步新增的補款取消。
7. **背景**:使用者對「退稅少收後怎麼處理」的回覆是:稅務局要求補件後如果有補退款,就補登進系統;沒有補退的,最後只能認列差異(待確認 CheckList 第 9 項)。補款另記一張表、不重新上傳申報表,是因為補退款沒有新的申報表可以上傳,而且補款日與原批次的入帳日常常不在同一個月,凍結要各看各的日期。實際退稅日維持批次入帳日、補款日另外記,是 Steve 定案的做法;補款金額不設上限、靠差異的底色提示,補款日不能晚於今天,補款表不存 BOL 與出口公司、退稅單不存補款合計與最近補款日(都能從別的資料算出來),也是 Steve 定案的做法。補款掛在 BOL × 工廠、有工廠已入帳就能補款、差額大的先補、超過的掛在 BOL、同一次補款共用編號並整筆取消,是 Steve 把實際退稅改成 BOL × 工廠時定的做法。補款欄、補款視窗的欄位、分配、檢查順序與提示照 Steve 逐項確認過的 BOL × 工廠雛型 `D:\Claude Cowork\BQL\Payment Mgmt\docs\雛型-退稅入帳登錄_BOLx工廠_草稿.html`;雛型不檢查關帳、不分角色,這兩項照本 Todo 做。

### T11 排程:每天凌晨檢查草稿與建單

1. **要做什麼**:TaskService 加一個每天凌晨跑的排程,三家出口公司逐家檢查全部草稿與部分已退的單、建立新的退稅單,使用者不用自己建單。
2. **改完使用者看到什麼**:
   - 每天早上進退稅頁,B/L Date 從建單起點(補建的起點,§2.8「上線順序」)到前一天、BOL 階段在 Importing 以後的 BOL 都已有退稅單;草稿與部分已退單裡還沒入帳的工廠,照最新的工廠發票、退稅率、付款條件重算過。
   - BOL 已取消的草稿不再出現在查詢頁(作廢,備註 `BOL Canceled`);BOL 已取消的部分已退單不作廢(T2 第 4 點第 11 步)。
   - 建不了的 BOL(略過清單)與 BOL 已取消的部分已退單只寫進排程的 log,不發 Teams 通知、不寄信。
3. **資料範例**(示意):建單起點是 2025-01-01,2027-03-15 凌晨排程跑 NBCP-E:先 `CheckDrafts` → 草稿 40 張、部分已退 5 張,其中 1 張草稿的 BOL 已取消、作廢,其餘重算;再 `CreateByBLDate`(NBCP-E、2025-01-01～2027-03-15)→ 只找還沒有退稅單的 BOL,建 6 張,略過 1 張(發票幣別不一致,寫 log)。接著 DJCP-E、TJZYJ-E 照樣跑。
4. **要改的地方**:
   1. 前提:T2(含第 4 點第 11 步 `CheckDrafts`)完成,端點已部署到 DEV。
   2. 排程寫成 TaskService 的外掛組件,比照現有外掛 `CAP.DEV.B.BQ.InputData`:它的部署檔在 `D:\Source Code\Deployment_Folder\TaskServiceAssembly\InputData\`,設定檔 `CAP.DEV.B.BQ.InputData.dll.config` 用 `PBSC.CAP.WEB.API.URL`、`PBSC.CAP.WEB.API.TOKEN` 兩個鍵呼叫 PBSC Web API〔查證〕。原始碼在哪裡、新開外掛還是加進既有的外掛、TaskService 怎麼排在每天凌晨,由 Will 決定。
   3. 設定:API 網址、排程專用帳號的 token、建單起點(補建的起點,也就是上線時補建近兩年 BOL 的起日,§2.8「上線順序」)。排程專用帳號與 token 由 Steve 建立、核發(先暫定這樣做);token 只放設定檔,不寫進原始碼、不進版控。
   4. 每次執行:取出口公司清單,跟 `TaxRefund:ExportCompanies` 是同一份(例如呼叫 `GET TaxRefund/InitialOption` 取出口公司代碼,做法由 Will 決定),逐家依序:
      1. 呼叫 `POST TaxRefund/CheckDrafts`。先檢查草稿再建單,剛建的單不會在同一次排程又被重算一次。
      2. 呼叫 `POST TaxRefund/CreateByBLDate`:B/L Date 起 = 設定的建單起點,迄 = 當天。
      - 一家失敗(API 回失敗或連不上)寫 log,繼續下一家。
   5. Log:每家寫建立張數、略過清單(BOL_NO、原因)、作廢張數、重算張數、失敗清單、BOL 已取消的部分已退清單(T2 第 4 點第 11 步),寫進 TaskService 的 log。
5. **不要做的事**:
   - 排程不要自己查資料庫判斷哪些 BOL 要建、哪些草稿要作廢:規則都在端點裡(T2),PG 人工呼叫 `CreateByBLDate` 與排程走同一套規則。
   - 不要用唯讀 token:本包的端點不開放唯讀 token(§2.10)。
   - 略過清單不要發 Teams 通知或寄信,只寫 log。
6. **怎麼測**:
   1. 在 DEV 手動觸發一次排程(觸發方式照 TaskService 現有的做法)→ log 有三家出口公司各一段;新建的單 `CreatedBy` 是排程帳號:
      ```sql
      -- CAPBARBELL(DEV)
      SELECT ExportCompany, Status, COUNT(*) AS Cnt, MAX(CreatedOn) AS LastCreated
      FROM   C_PM_TaxRefund WHERE CreatedBy = '<排程帳號>'
      GROUP BY ExportCompany, Status;
      ```
   2. 馬上再觸發一次 → 三家的建立張數都是 0;草稿與部分已退的單都被重算(`ModifiedOn` 更新)。
   3. 建單起點改成較晚的月份(DEV 有資料的月份)→ 只建這個起點以後的 BOL。測完改回。   4. 把設定裡的 token 改錯 → 三家都回 401、log 記下,排程不中斷、不影響下一家。測完改回。
   5. 不該變的:TaskService 其他排程照常執行。
   6. 資料量:建單起點設成兩年前,在 DEV 跑一次,把三家各自的執行時間寫進完成回報(上線時補建近兩年的 BOL 後,`CheckDrafts` 每天要重算的單會變多)。
7. **背景**:建單改成排程、拿掉查詢頁的建單按鈕,是 Steve 定的做法:使用者不用記得每個月去建單。建單起點固定在補建的起點,所以端點只找還沒有退稅單的 BOL(T2 第 4 點第 3 步),每天處理的量不會隨上線時間變長。建單起點用補建的起點、不用上線當月,是 Steve 定的:B/L Date 在上線前、發票在補建之後才 Closed 的 BOL,排程才建得到。保留端點讓 PG 指定區間補建,也是 Steve 定的。每天另外檢查全部草稿,是因為建單只找 Importing 以後四個階段的 BOL,已取消或退回 Processing 的 BOL 在建單查詢裡找不到,不另外檢查就作廢不到。排程帳號與 token 先暫定用排程專用帳號。

### T12 修改已入帳工廠的實際退稅日與實際退稅額(2026-12-30 加)

1. **要做什麼**:已入帳的工廠,由 `Tax Refund Manager` 修改這家工廠的實際退稅日,以及它在這一批的申報明細逐列實際退稅金額。只改這一家,同一批的其他工廠不動:同一批各工廠實際收到稅款的日期可能不同。
2. **改完使用者看到什麼**:
   - 入口:BOL 清單視窗展開工廠表後,已入帳工廠的 Actual Refund Date、Actual Refund 兩格可以點(只有 `Tax Refund Manager` 看得到);沒入帳的工廠兩格空白、不能點。
   - 修改視窗:標題 `Edit Actual Refund — {CAP#} / {工廠}`;欄位:Actual Refund Date、這家工廠在這一批的申報明細(Seq No.、Ref No.、Purchase Invoice No.、可退税额、實際退稅金額可改)、合計、Reason(必填)。
   - 工廠的 Actual Refund 等於明細加總加上分到這家工廠的有效補款,不能直接改總數。
   - 改完以後跟著變:工廠的差異;退稅單的實際退稅額與差異;批次的入帳金額;BOL 列的最後實際退稅日(取各工廠最晚的日期);第二層的實際退稅日(T8);底色(§2.9)。
3. **資料範例**(示意):CA38-019 的 ZJYT 在批次 202612-811,實際退稅日 2026-11-05、實際退稅額 2,392.92;同一批的 ZJHS-3 也是 11-05。把 ZJYT 改成 2026-11-10、2,400.00 → ZJYT 的實際退稅日變 11-10,ZJHS-3 仍是 11-05;BOL 列與第二層 811 那一列都顯示 11-10;批次的 `ReceivedDate` 仍是 11-05。
4. **要改的地方**:
   1. `TaxRefundBatchService.UpdateFactoryActual(request)`。檢查依序,任一項不通過就回對應訊息:
      1. 不是 Manager → `Only Tax Refund Manager can do this.`
      2. 原因沒填(上限 500 字)→ `Please enter the reason for the change.`
      3. 工廠沒入帳 → `This factory has not been refunded, so there is nothing to change.`
      4. 批次不存在或已作廢 → `The batch is not found or has been voided.`
      5. 明細不屬於這家工廠這一批、金額沒填、金額小於 0。
      6. 實際退稅日:必填;不能晚於今天(伺服器日期);不能早於申報日;要早於這家工廠或掛在 BOL 的有效補款的補款日(和新增補款「補款日要晚於入帳日」的規則一致,T10)。
      7. 什麼都沒改 → `Nothing was changed.`
      8. 原本與新的實際退稅日都 `CheckFrozen`(§2.7)。
   2. 一個交易:交易內再讀一次批次與工廠,被別人改過或批次已作廢 → `This factory was changed by someone else. Please reload and try again.`;寫明細的 `ActualRefundAmount` 與工廠的 `ActualRefundDate`;重算工廠與退稅單的實際退稅額、差異(含補款),重算批次的 `ReceivedAmount`;寫一筆 `CAPLogs`(工廠、批次、日期與金額的原值→新值、改過的明細、原因)。
   3. 查詢:BOL 清單的最後實際退稅日、第二層的實際退稅日,都從工廠層取 `MAX(ActualRefundDate)`(T3、T8)。
   4. T9 作廢批次的凍結檢查加上這批工廠最早的實際退稅日(§2.7)。
   5. Controller:`POST TaxRefund/Factory/UpdateActual`。
   6. 前端:BOL 清單工廠表的兩格可點(只限 Manager)、修改視窗;存檔後重新查詢。
5. **不要做的事**:
   - 不要整批連動:改一家工廠,不動同一批其他工廠的日期。
   - 不要讓使用者直接改工廠的實際退稅額總數:它要等於明細加總加補款,否則和明細對不起來。
   - 不要改批次的 `ReceivedDate`。
6. **怎麼測**:
   1. 一般使用者看不到可點的兩格;直接打 API → `Only Tax Refund Manager can do this.`
   2. 照第 3 點的範例修改 → ZJYT 的日期與金額、退稅單合計、批次入帳金額、BOL 列與第二層的日期都跟著變;ZJHS-3 不變;`CAPLogs` 有一筆原值→新值。
   3. 逐項觸發第 4 點第 1 步的各個檢查 → 回對應訊息,資料都不變。
   4. 凍結:關帳日設在原日期或新日期以後 → 被擋。
   5. 測完改回原值。
7. **背景**:2026-12-29 Will 提出、本人同意:原本只能作廢整批再上傳;同一批各工廠實際收到稅款的日期可能不同,要能逐家修改。最後實際退稅日與第二層的實際退稅日改成取工廠最晚的日期,是本人 2026-12-29 定的。

## 5. 跟其他包的關係

- 用到別包的:B 建的會計月份表 `C_PM_AccountingPeriod`(分工總表 §2.10),T8 用它歸月;還沒有的月份暫用日曆月(§2.8 #22)。其他只讀 PBSC 既有的表(例外是 T6 代為補 `VENDOR.CompanyTaxId`,§2.2 末段)。
- 與 C 共用:出口起算付款日的計算類別 `PBSC.CAP.WebApi\Services\CoverSheetII\ExportPaymentDateService`(規格在分工總表 §2.11)。單獨開一張小 PR 先合進 master,兩包再從 master 取得(§3)。C、E 是同一位工程師,兩包都在 `PBSC.CAP.WebApi` 這個 repo,各自的分支會同時改到 `ConfigureAndDI.cs`,都只加在清單最後。
- C 用到本包的:CoverSheet II 報表與本包在同一個庫,C 直接 JOIN 讀本包的表,不經 API。正式站要先建好本包的表,C 才能上含 T7 的版本(§3)。本包保證下列欄位在各狀態有值。
  - 退稅單層:以 `C_PM_TaxRefund.BOL_NO = PO_BOL.BOL_NO AND C_PM_TaxRefund.Status <> 0` 串接,一張 BOL 最多一列。
  - 工廠層:再以 `C_PM_TaxRefund_Factory.TaxRefundUID = C_PM_TaxRefund.UID AND C_PM_TaxRefund_Factory.VENDOR_NO = 報表那一列的工廠` 串接,一張 BOL 的一家工廠一列。報表一列是 CAP# 加工廠,正好對上這一層;轉艙列的工廠是原進倉工廠(§2.2)。
  - 工廠發票層:再以 `C_PM_TaxRefund_Invoice.TaxRefundUID = C_PM_TaxRefund.UID AND C_PM_TaxRefund_Invoice.Status <> -1` 串接,一張工廠發票一列。這一層沒有工廠欄:用 `C_PM_TaxRefund_Invoice.INV_NO = PO_INVOICE_HEADER.INV_NO` 串 `PO_INVOICE_HEADER`(`INV_NO` 是它的主鍵,一列只會串到一列)取 `VENDOR_NO`,對回報表的工廠列。轉艙的列(`SourceType 1`)的 `INV_NO` 是原進倉工廠發票的發票號,這一層也沒有原進倉 CAP# 的欄:同樣用 `INV_NO` 串 `PO_INVOICE_HEADER`,`VENDOR_NO` 是原進倉工廠,再以那張發票的 `BOL_NO` 串 `PO_BOL` 取 `EXPORT_REFERENCE`,就是原進倉 CAP#,兩個值一起對回報表的轉艙列。報表一列是 CAP# 加工廠,同一工廠在同一張 BOL 有多張發票時,C 要自己加總金額、決定日期怎麼取。

| 報表欄 | 表與欄位 | 從哪個狀態起有值 |
|---|---|---|
| R 退稅率 | 工廠層 `C_PM_TaxRefund_Factory.TaxRate`,或工廠發票層 `C_PM_TaxRefund_Invoice.TaxRate`;整張 BOL 是 `C_PM_TaxRefund.TaxRate`(品項退稅率不同時是 NULL) | 100 |
| S 應退稅額 | 工廠層 `C_PM_TaxRefund_Factory.RefundAmountExpected`(= 那家工廠名下工廠發票層 `RefundAmount` 加總);整張 BOL 合計是 `C_PM_TaxRefund.RefundAmountExpected` | 100 |
| T 預計退稅日 | 工廠層 `C_PM_TaxRefund_Factory.ExpectedRefundDate`;整張 BOL 是 `C_PM_TaxRefund.ExpectedRefundDate`(各工廠最晚的一天)。都可能 NULL | 100 |
| U 申報日 | 工廠層 `C_PM_TaxRefund_Factory.DeclarationDate`;退稅單沒有這一欄 | 那家工廠入帳後 |
| V 實際退稅日 | 工廠層 `C_PM_TaxRefund_Factory.ActualRefundDate`:批次入帳日,不是補款日;有補款也不變(補款日只記在 `C_PM_TaxRefund_Supplement.ReceivedDate`,報表沒有對應的欄);退稅單沒有這一欄 | 那家工廠入帳後 |
| W 實際退稅額 | 工廠層 `C_PM_TaxRefund_Factory.ActualRefundAmount`(= 那家工廠名下申報明細逐列實際退稅金額的加總 + 分到這家工廠的有效補款;不含掛在 BOL 的補款);整張 BOL 是 `C_PM_TaxRefund.ActualRefundAmount`(含掛在 BOL 的補款) | 那家工廠入帳後 |
| X 差異 | 工廠層 `C_PM_TaxRefund_Factory.DifferenceAmount`(= 工廠層 W − S,不含掛在 BOL 的補款);整張 BOL 是 `C_PM_TaxRefund.DifferenceAmount`(含掛在 BOL 的補款);登錄或取消補款時跟著重算;文字在 `C_PM_TaxRefund.Remark` | 那家工廠入帳後 |
| S、W、X 的幣別 | `C_PM_TaxRefund.Currency`:納入發票的幣別(§2.4),一張 BOL 一個值;這張 BOL 的 S、W、X(含工廠層、工廠發票層)都是這個幣別,本包沒有換算。目前三家出口公司都是 `RMB` | 100 |
| 狀態 | `C_PM_TaxRefund.Status`:100、300 部分已退、400(§2.3);一家工廠入帳了沒,看工廠層 `BatchUID` 有沒有值 | 100 |
| 申報退稅額(Excel 沒有的欄) | 工廠層 `C_PM_TaxRefund_Factory.DeclaredRefundAmount`;整張 BOL 是 `C_PM_TaxRefund.DeclaredRefundAmount` | 那家工廠入帳後 |
| 底色參數 | `C_PM_TaxRefund_Param.DiffTolerance`、`DelayDays`:依退稅單的 `ExportCompany` 與 `Currency`(上面「S、W、X 的幣別」那一列),取 `ExportCompany`、`Currency` 都相同、`Status = 1`、`EffectiveFrom` ≤ 今天的最新一筆。C 取參數的條件要有出口公司與幣別兩個,不能只用出口公司。`DiffTolerance` 的單位就是那一筆的 `Currency`。查不到那一筆時,那張單不套 §2.9 第 1～3 條 | 這家出口公司的這個幣別設定參數後 |

  - Z 欄由 C 用共用類別自己算(分工總表 §2.8);本包快照裡的 `PaymentDueDate` 是建單當下用同一個算法算的,C 不必讀它。工廠付款條件事後被改時,C 即時算出的 Z 與本包存的可能不同;T 欄以本包存的 `ExpectedRefundDate` 為準(分工總表 §2.11)。
  - Y 欄 C 取 AP 的工廠 Payable(分工總表 §2.8),不是本包的 `InvoiceAmount`、`FactoryAmount`;兩者可能有少數不同(§2.8 末段)。
  - GP 欄由 C 計算,只用到本包的 S。
  - AA 欄(工廠到票日期)不從本包取:到票日存在 AP 的工廠發票層(工作包 F),C 經 AP API 讀;本包的表沒有到票日。
  - 排程作廢退稅單、作廢批次後對應欄位會清空或改狀態,新增或取消補款(T10)後 W、X 會變,C 每次查詢都即時讀,不要另存一份。分到工廠的補款已經算進工廠層的 W、X,C 讀這兩欄不必讀 `C_PM_TaxRefund_Supplement`。
  - 掛在 BOL 的補款(`C_PM_TaxRefund_Supplement.VENDOR_NO IS NULL`)報表先不計:C 的退稅欄對到工廠層,不另外處理這種補款。有這種補款的 BOL,大胖子表的退稅合計會比退稅頁少那一筆(Steve 定:補退超過少收金額的可能性很低)。退稅單沒有補款合計、最近補款日的欄位;補超過少收的差額時 X 會是正數,這是正常資料,照 §2.9 的底色規則處理。
  - CoverSheet II 的底色用 §2.9 的同一套規則與參數;參數依每張退稅單的出口公司與幣別取(上表「底色參數」那一列)。
- 與 A、D:沒有共用的檔案,也沒有程式先後(A、D 改的是 AP 系統與發票匯入程式)。
- 本包會新增或修改的檔案:
  - 修改:`PBSC.CAP.WebApi\ConfigureAndDI.cs`(T1)、`PBSC.CAP.WebApi\appsettings.json` 與各環境的設定檔(`TaxRefund:ExportCompanies`、`TaxRefund:ManagerRole`)、`D:\Source Code\WEB\ProductionPBSC\Web.config`(T3,只加一個鍵)。`TaxRefund:ExportCompanies` 的每一筆改成顯示名稱加出口公司代碼(T1)。
  - 新增(後端):§2.10 表列位置底下 `TaxRefund` 相關的檔;`ExportPaymentDateService` 不在本包的分支裡建,由獨立的小 PR 建(§3)。
  - 寫入 PBSC 既有表的資料(不改結構、不改檔):`VENDOR.CompanyTaxId` 與 `CAPLogs`(T6,§2.2 末段)。
  - 新增(其他):退稅前端的新 repo;`D:\Source Code\WEB\ProductionPBSC\Module\React\TaxRefund\LinkTo.aspx(.cs)`;`D:\Source Code\~SQL\~Table\` 九個建表腳本;WebSiteMap 選單的 SQL 腳本;TaskService 的排程外掛與它的設定檔(T11,位置由 Will 決定)。
  - 附件做法定了以後會改到的檔(可能含 PBSC 站台的 `CAPAttachService` 相關檔),由 Will 補列並告訴 Steve(T4)。

## 6. 完成標準

1. DEV 的 CAPBARBELL 有九張表(含工廠層 `C_PM_TaxRefund_Factory`,`(TaxRefundUID, VENDOR_NO)` 唯一),`C_PM_TaxRefund_DeclFormat` 有三家出口公司的初值;`C_PM_TaxRefund.Currency` 與 `C_PM_TaxRefund_Param.Currency` 都是 varchar(30),`C_PM_TaxRefund_Param` 的唯一索引是 `(ExportCompany, Currency, EffectiveFrom)`、篩選條件 `Status = 1`;`dotnet build PBSC.CAP.WebApi.sln` 0 錯誤;`GET TaxRefund/InitialOption` 回應正常(T1)。
2. T2 怎麼測第 2 步所選月份的 NBCP-E BOL 建單後,每張有納入工廠發票的 BOL 有且只有一張沒作廢的退稅單,工廠層每家工廠一列、應退稅額加總等於退稅單;沒有工廠發票的 BOL、免費樣品訂單、進倉 BOL(`SHIP_TO_COUNTRY = 'CHINA'`)沒有退稅單;快照的發票金額與用發票明細重算的結果一致;退稅單的 `Currency` 是納入發票的幣別,程式沒有寫死人民幣,同一張 BOL 的納入發票有兩種幣別時不建單、略過原因是「發票幣別不一致」,整張都是別種幣別時照樣建單(幣別的判斷是不碰資料庫的純方法,這幾種情況用假資料的單元測試確認、全部通過,沒有為了測試去改 DEV 的 `PO_INVOICE_HEADER`;測試程式放在哪裡已在完成回報說明);退稅率逐品項取;轉艙 BOL 用原進倉工廠的金額,單價跟一般發票一樣乘原進倉工廠發票的 `Ref_Exchange_Rate`,快照的 `INV_NO` 是原進倉工廠發票的發票號,用它串得到原進倉 CAP#;T2 怎麼測第 4 步比對的 CAP# 的 R、S、T、Z 與 Excel 一致,查不到付款條件、取不到退稅率或增值稅率的 BOL 照樣有退稅單,算不出來的欄位是 NULL 且有警示,不在略過清單;重算時每張發票照目前的條件重判,沒有手動排除發票的功能(T2、T3、T4)。
3. 出口起算付款日用的是與 C 共用的計算類別,本包沒有另一份算法(T2)。
4. `TaxRate` 或 `Default4ERAD` 改了以後,已入帳的工廠退稅率與應退稅額不變。改工廠付款條件後,已入帳的工廠付款天數、出口起算付款日、預計退稅日不變;還沒入帳的工廠(草稿與部分已退)要到排程每天檢查時才會跟著變;畫面沒有重算按鈕;重算後沒有納入發票的工廠層保留並標 −1(T2、T3、T11)。
5. 從 PBSC 選單 C → C.Accounting 可以進到退稅頁,只有兩個退稅角色看得到;明細的工廠、發票日、轉艙列的原進倉 CAP# 是用 `INV_NO` 串 `PO_INVOICE_HEADER` 即時取的,`C_PM_TaxRefund_Invoice` 沒有這三個欄位;出口報關文件與提單可以上傳、下載,掛在 BOL 底下;Company 下拉顯示 `NBZH ( CAP-NB )`、`TJZHJ ( CAP-TJ )`、`TJZYJ ( CAP-TJZYJ )`,查詢送出出口公司代碼;退稅單明細的標題是 CAP#(T1、T3、T4)。
6. 查詢頁三層與上傳預覽照 §2.9 上底色:延遲整列、入帳晚了的日期格、超過容許值的差異格,延遲與入帳晚了逐家工廠判斷;BOL 清單有「最後…」欄、「共 N 批」與 ▸ 工廠展開表,沒有重算按鈕與勾選框;Tax Refund Setting 的廠商稅籍查詢只查不改;新增資料一律按鈕跳出視窗、儲存或取消,日期欄用日期選擇器;容許值與延遲天數依出口公司與幣別取今天生效的那一筆(上傳預覽用申報表的幣別),查不到時那個幣別不上底色並提示「尚未設定退稅參數」;參數視窗的列出、新增、修改都帶幣別,同公司同幣別同生效日不能重複新增。各畫面金額欄的幣別依退稅單的 `Currency`(上傳視窗依申報表格式的幣別)顯示,人民幣顯示 ¥、其他顯示幣別代碼,畫面與程式沒有寫死 ¥(T3、T4、T6、T7、T8、T10)。
7. 關帳只有 `Tax Refund Manager` 能做;`C_PM_Close` 沒有狀態欄,最新關帳日是這家出口公司最大的 `ClosingDate`;申報日或入帳日在關帳日當天與以前的入帳登錄、作廢批次在 Service 被擋,直接打 API 也一樣;沒關帳的月份不受影響(T5、T7、T9)。
8. 寧波的 202609 001 原檔可上傳預覽,金額與筆數同 §2.5;天津原檔也可上傳預覽,金額與筆數同 §2.5;選錯格式(寧波公司上傳天津檔、天津公司上傳寧波檔)與沒設定格式都會被擋;改過報關單號的測試檔能自動帶出 CAP#;帶不出的可以輸入 CAP#,不存在或別家公司的被擋;每一列依供货方纳税号對到工廠,一張報關單對到兩個 CAP# 時依工廠自動分、兩張都有同一家工廠時下拉選,稅籍號碼對到多家、工廠不在這張 BOL、工廠已入帳都被擋(§2.3 代碼 2、8～11);同一張 BOL 的另一家工廠可以入新批次;稅籍號碼找不到廠商時選工廠按「是」只補空白的 `CompanyTaxId`、寫一筆 `CAPLogs`、Vendor IV Edit Log 查得到,已有值的不改;退稅單幣別跟申報表不同的也被擋(§2.3 代碼 7),還沒有退稅單、確認時要補建的 BOL 用補建會得到的幣別比(這一種用假資料的單元測試確認);對到的 BOL 應退稅額算不出來時,預覽列出提醒、不擋確認入帳;讀檔用哪個套件的實測結果已回報(T6)。
9. 申報日、入帳日、CAP# 缺一不能確認入帳;申報日或入帳日晚於今天(伺服器日期)也不能確認,直接打 API 也被擋,等於今天可以;批次的明細可退税额合計 = 批次的申報退稅額(寧波格式另外等於表頭「申报退税额」)、批次記下上傳時用的申報表格式、各列實際退稅金額合計 = 批次入帳金額;每個 BOL × 工廠的申報退稅額與實際退稅額 = 名下明細加總(入帳當下;之後登錄的補款另外加進實際退稅額,第 15 條),差異 = W − S、只落在那個 BOL × 工廠,退稅單是已入帳工廠的合計;明細記下稅籍號碼與工廠;已入帳的工廠都有批次,BOL 的工廠全部入帳才是 400、部分入帳是 300;退稅單(含確認時補建出來的)幣別跟申報表不同時不能確認,直接打 API 也被擋(補建出來的那一種用假資料的單元測試確認),一個批次裡的單都是申報表格式的那個幣別;確認中途不通過時那一批整批不寫(T7)。
10. 查詢頁的月份列、合計列、第二層申報列金額與 SQL 加總一致;已退稅報關數不算部分已退,未退稅額算到還沒入帳的工廠;第二層批次列只含該批入帳的工廠,有掛在 BOL 的補款時多一列「補款(掛在 BOL,不分批次)」;月份列、合計列與工具列的合計文字依幣別分開,不同幣別沒有加在一起,只有一種幣別時合計只有一組;歸月用會計月份,沒有對照的月份標「暫用日曆月」;年度起訖、Non-Zero 篩選正常;點報關數能開 BOL 清單;底色照 §2.9 第 5 條(T8)。
11. 沒有手動作廢退稅單的按鈕與端點;作廢批次只有 `Tax Refund Manager` 能做,沒有角色的帳號直接打 API 也被擋;作廢批次後只有那一批的工廠退回未申報,單依剩下的工廠回到 100 或 300、留撤回紀錄,可以重新上傳同一批次(T9)。
12. 中文欄位(備註、纳税人名称、商品名称、撤回原因、補款的說明與取消原因)存進資料庫再讀出來不是問號(T4、T7、T9、T10)。所有端點用唯讀 token 呼叫都是 401。
13. PBSC 既有功能不受影響:沒有改 PBSC 既有資料表的結構,海關預錄單、Shipment Mgmt 的 API 與入口照常。
14. 完成回報裡列出上線前要由 Steve 設定的項目:正式站建表、會計人員的 PBSC 帳號與兩個退稅角色、選單、`Web.config` 與 `appsettings.json` 的設定鍵、前端網址、底色參數初值(`C_PM_TaxRefund_Param`:三家出口公司各一筆,`Currency` 都是 `RMB`)、各出口公司的申報表格式初值、排程專用帳號與 token、排程的建單起點(補建的起點);並寫明上線順序照 §2.8「上線順序」那一列(PG 補建近兩年的 BOL、使用者從舊到新上傳過去兩年的申報表入帳、最後才設關帳日),以及 T11 怎麼測第 6 步量到的排程執行時間。
15. 有工廠已入帳的單(300、400)可以登錄補款:系統依差額由大到小建議分給實退少於應退的已入帳工廠,超過的掛在 BOL;使用者可以改分配金額、刪列,各列合計要等於補款金額;同一次補款共用補款編號,0 元的分配列不寫入;補款日要晚於分到的工廠的入帳日、不能晚於今天(伺服器日期,直接打 API 也被擋)、金額大於 0、說明必填,`Tax Refund User` 就能新增;補款金額不設上限,補超過少收的差額時不擋,差異變成正數,超過容許值時有底色;取消只有 `Tax Refund Manager` 能做、原因必填、整個補款編號一起取消,沒有角色的帳號直接打 API 也被擋;補款不能修改,取消後補款列還在。新增或取消後,工廠層的實際退稅額 = 名下明細實際退稅金額加總 + 分到的有效補款、退稅單 = 已入帳工廠加總 + 掛在 BOL 的有效補款,差異 = W − S,與 SQL 直接從申報明細與 `C_PM_TaxRefund_Supplement` 重新加總的結果一致;畫面的補款合計也是從補款表加總,退稅單不存補款合計與最近補款日,補款表不存 BOL 與出口公司;實際退稅日、批次的入帳金額與申報明細不變。補款日在關帳日當天與以前的新增與取消在 Service 被擋,原批次的月份已關帳不影響。這一批的工廠有有效補款,或這張 BOL 有掛在 BOL 的有效補款時不能作廢批次,補款都取消後才能作廢(T10、T9)。
16. 排程每天凌晨三家出口公司逐家跑:先檢查全部草稿與部分已退(草稿 BOL 取消的作廢、備註 `BOL Canceled`;部分已退的 BOL 取消不作廢,寫進 log;其餘重算還沒入帳的工廠,退回 Processing 的不作廢),再呼叫 `CreateByBLDate`(補建的起點～當天);`CreateByBLDate` 只建還沒有退稅單的 BOL,PG 直接呼叫同一支可以指定任意區間;已退稅(400)的單建單與重算都不碰,部分已退單裡已入帳的工廠也不動;略過清單只寫 log;查詢頁沒有建單按鈕(T2、T3、T11)。

## 7. 本包不做

- 會計月份表 `C_PM_AccountingPeriod` 的建表與資料:B 包;本包只讀。
- 報表 AA、R～X 欄的查詢與畫面、CoverSheet II 上的底色與欄位權限、Y 與 Z 欄,以及 GP 欄的計算:C 包。本包只負責退稅頁自己的底色(§2.9)。
- 讀 AP 的 Payable、付款資料,或呼叫 AP 的 API:本包不做;AP API 只有 C 使用。
- 工廠到票日期(Excel AA 欄)的登錄與儲存:工作包 F(存在 AP 的工廠發票層);AA 欄的查詢是 C 包。本包不存、不填、不顯示到票日。
- 工廠 claim(CR-FACTORY、DR-FACTORY)的退稅:不納入(§2.8)。
- 工廠發票一關帳就即時建退稅單:建單由排程每天跑一次(T11,§2.8 #18),查詢頁沒有建單按鈕。
- 重算後一張發票都不納入的草稿(例如 BOL 退回 Processing):這期不另外處理,照常留著草稿;那些工廠層照 T2 標 −1。
- 排程略過清單的通知(Teams、Email):不做,只寫 log。
- 手動排除、恢復發票:不做。哪些發票納入只看 §2.4 的條件,由建單與重算判斷(T2)。
- 備查文件整包下載(#10)、Excel 退稅紀錄匯入(#16;上線時改由使用者從舊到新上傳過去兩年的申報表入帳,§2.8「上線順序」)、待申報與逾期提醒(使用者不會在申報當下進系統)、留言頁籤。
- 修改 Vendor 已有的稅籍號碼:本包只補空白,改既有值到 Vendor IV。工廠稅號對照表:不建,稅籍號碼只存在 `VENDOR.CompanyTaxId`。
- 補款分配時加回已刪掉的工廠、重新自動分配按鈕;工廠層的狀態欄:不做(T3、T10)。
- 申報後再補登入帳、入帳後手動指定 BOL 或重新比對、單張撤回申報或入帳、不退稅轉內銷狀態:使用者收到退稅款才上傳,申報與入帳一次登錄;登錄錯了作廢批次重來(T9)。手動作廢退稅單也不做,只在 BOL 取消時由排程作廢(T11)。入帳後稅局補退的款項用補款登錄(T10),不重新上傳申報表;補款不能修改,登錄錯了取消後重新新增。
- 會計分錄與會計系統輸出(含差異沖銷、Journal Export):本包不做,退稅只做登錄與追蹤。差異原因代碼也不做(會計已答)。
- 跑正式站的 `CustomNO` 抽查(Steve 在 T6 開始前跑)、修正 `B_Customs_Declaration_Summary` 的 `CustomNO` 資料(海關預錄單的使用者)。
- 反關帳、按期間鎖定。AP 的關帳不動。
- 幣別換算:本包不做。發票是什麼幣別,退稅單就是什麼幣別;同一張 BOL 的發票有兩種以上幣別時不建單(§2.4),不同幣別的金額不相加(T3、T8)。
- 人民幣以外的申報表格式:目前只有寧波、天津兩種,金額都是人民幣。別種幣別的退稅單可以建單、查詢,但要等有對應幣別的申報表格式(新的讀檔類別,§2.5)才能上傳申報表入帳。
- 上線前置(正式站建表、參數初值、申報表格式初值、角色、選單、設定鍵、前端網址):Steve 執行(§3)。

---
<!-- 以下為附錄:修訂紀錄。交付版可自此截斷。 -->
## 附錄. 修訂紀錄

- 2026-12-30:Will 提出、本人同意的三項(Will 直接改本文,本人 2026-12-30 指示)。
  - 新增 T12:`Tax Refund Manager` 逐家工廠修改實際退稅日與明細實際退稅金額。§2.2(工廠層 `ActualRefundDate`、批次 `ReceivedDate`、`ReceivedAmount`)、§2.7、§2.8 #14、T8 第二層的實際退稅日、T9 的凍結檢查跟著改。原寫:實際退稅日就是批次入帳日,登錄錯了只能作廢批次後重新上傳。
  - 重複上傳同一批次改成確認後覆蓋:舊批次作廢保留,有補款或已關帳時擋下,所有人都能覆蓋,覆蓋原因自動記錄(T6、T7、§2.7、§2.8 #14)。原寫:預覽顯示「批次已存在」、不能確認。
  - 上傳的申報表存成附件:T7 確認入帳時由後端在交易內存到 CapWebAPI,失敗整批不入帳;T8 第二層加申報表欄;§2.2 `SourceFileNames`、§2.8 加一列;CapWebAPI 白名單加 `.xls,.xlsx`。原寫:只存檔名。

- 2026-12-09 02:56:實際退稅改記在 BOL × 工廠(Steve 2026-12-08～12-09 逐項檢視 BOL × 工廠雛型後定案,2026-12-09 同意照改法檔改,原話「由 Claude 照改」)。改法檔 `D:\Claude Cowork\BQL\Payment Mgmt\docs\PBSCC-6709\_待改\PBSCC-6714_工作包E改法-BOLx工廠_20261209.md`;設計依據 `C:\Users\user\AppData\Local\Claude-Data\claude_pzs8sxrjxfjjc\side-session-notes\local_dc088dc0-29a1-4b59-9d1b-65ce5cbf0d42\工作包E_BOLx工廠改法清單_20261209.md`;雛型 `D:\Claude Cowork\BQL\Payment Mgmt\docs\雛型-退稅入帳登錄_BOLx工廠_草稿.html`。
  - 起因:會計 Excel(2026 DJCP)同一個 CAP# 的不同工廠分在不同月份申報;Rita 天津申報檔一個 CAP# × 一家供貨方一張增值稅發票、一張報關單可對到兩個 CAP#。原設計一張 BOL 只能入一個批次(代碼 5 擋第二批)。
  - 改了:抬頭(相依、範圍)、§1、§2.1、§2.2(新表 `C_PM_TaxRefund_Factory`;退稅單拿掉 `BatchUID`、`DeclarationDate`、`ActualRefundDate`、`ExportDate` 與 `BatchUID` 索引,三個金額改成工廠層彙總;BatchLine 加 `SupplierTaxNo`、`VENDOR_NO`、`MatchMethod 2`;補款表加 `SupplementNo`、`VENDOR_NO`;末段加 `VENDOR.CompanyTaxId` 與 `CAPLogs` 的寫入)、§2.3(加 300 部分已退;對應結果拿掉 5、2 改義、加 8～11)、§2.4(進倉 BOL 排除、工廠層加總、預計退稅日逐家工廠)、§2.5(稅籍號碼對工廠)、§2.6、§2.7、§2.8(#14、#18、上線順序、#20、CAP# 記憶、CheckList 第 9 項,新增工廠稅籍號碼、進倉 BOL、重算按鈕三列)、§2.9(延遲與入帳晚了逐家工廠)、§2.10(九張表、五個列舉、`TaxRefundFactoryRepository`)、§3 上線前置、T1～T4、T6～T11(T5 未改)、§5(C 的串法加工廠層,U～X 改讀工廠層,掛在 BOL 的補款報表先不計)、§6 第 1、2、4、6、8、9、10、11、14、15、16 條、§7。
  - Steve 同日另定(改法檔 §8):A 部分已退的 BOL 被取消時不作廢,已入帳工廠不動、未入帳工廠照 B,排程 log 列出;B 重算後沒有納入發票的工廠層保留並標 −1,應退當 0,狀態只看有納入發票的工廠;C 批次、申報日、實際退稅日、出口日期只放工廠層,申報、實際、差異三個金額留在退稅單當彙總,入帳、作廢、補款時同交易重算;D 排程建單起點改成補建的起點(兩年前)。大胖子表(工作包 C)退稅欄照舊對到工廠、掛在 BOL 的補款先忽略,工作包 C 不改;DEV 退稅資料建置取消。
  - 原寫法摘要:實際退稅記在退稅單(一張 BOL 一個批次,代碼 5「退稅單已經在別的批次」擋第二批);狀態只有 100、400、0;補款只限 400、一筆一列掛在退稅單;BOL 清單有 Recalculate 按鈕與勾選框、申報欄位不加「最後」;Tax Refund Setting 兩個區塊;預計退稅日、延遲底色看整張單;上線起點是上線當月第一天,之前的留在 Excel;排程只檢查草稿。
  - Will 已完成要重做的範圍(`origin/feature/PBSCC-6714`):T1 加建工廠層、改退稅單/BatchLine/補款表欄位、加列舉值;T2 `CreateOne` 同時建工廠層、`Calculate` 算工廠層、`Recalculate` 開放 300 且只重算未入帳工廠、`CheckDrafts` 含 300、`GetFactoryInvoiceLines` 排除進倉 BOL;T3 後端(71ac548)`GetList` 改回最後申報、批次數、工廠層清單,`BatchUID` 篩選改看工廠層,`GetBatchLinesByBOL` 加工廠,拿掉前端 Recalculate,加廠商稅籍查詢;T4 API(5bfaa16)`GetDetail` 加工廠層清單;T6(9326dcf)拿掉代碼 5、加工廠對應與代碼 2、8～11、讀稅籍號碼欄、新增代為補稅籍號碼端點;T7(319f3f3)入帳改寫工廠層並重算退稅單、明細多寫稅籍號碼與工廠;T8(be25a1b)SQL 改從工廠層取、第二層加掛在 BOL 的補款列、延遲逐家工廠;T9(271969a)只清那一批的工廠、補款擋法改看工廠與掛在 BOL;T10(38be65f)補款分配、補款編號、整筆取消、`RecalculateActualRefund` 改兩層。T5(1949bcf)不受影響。
- 2026-12-04 14:42:建單改由排程、Company 顯示 AP 名稱等 14 點(Steve 2026-12-03、2026-12-04 在退稅討論對話逐項定案,2026-12-04 下開工指令)。改法清單:`C:\Users\user\AppData\Local\Claude-Data\claude_pzs8sxrjxfjjc\side-session-notes\local_dc088dc0-29a1-4b59-9d1b-65ce5cbf0d42\工作包E_排程建單與Company顯示改法清單_20261204.md`。
  - Company 顯示 `NBZH ( CAP-NB )`、`TJZHJ ( CAP-TJ )`、`TJZYJ ( CAP-TJZYJ )`,背後對到 NBCP-E、DJCP-E、TJZYJ-E;`TaxRefund:ExportCompanies` 每一筆改成顯示名稱加代碼(§1、§2.1、§2.8、T1、T3、§5、§6)。原寫:下拉直接顯示出口公司代碼。
  - 退稅單明細標題改用 CAP#(T4)。原寫 `Tax Refund : <BOL No>`。出口金額(US$)維持不顯示,不改。
  - 建單改由 TaskService 每天凌晨排程:新增 T11;拿掉查詢頁的 Create 按鈕與補建視窗(T3);§2.8 #18 與上線起點那一列、§3、§6、§7 跟著改。`CreateByBLDate` 保留,收出口公司與 B/L Date 起訖,排程用「上線當月第一天～當天」呼叫,PG 也可以直接呼叫指定任意區間;查詢加 NOT EXISTS,只找還沒有退稅單的 BOL(T2 第 4 點第 3 步)。原寫:查詢頁按鈕依區間補建,再跑同區間會重算草稿。
  - 新增 `CheckDrafts`(T2 第 4 點第 11 步,Controller 改成三支):每天逐張檢查全部草稿,BOL 已取消的作廢(備註 `BOL Canceled`、`ModifiedBy` 是排程帳號),其餘重算,退回 Processing 的不作廢。T2 怎麼測加第 14 步。
  - 已退稅(400)的單建單與重算都直接跳過,拿掉略過原因「已退稅,工廠發票有異動」(T2 第 4 點第 8 步)。理由(Steve):發票已拿去向稅局申請,不會再改;要調整走 CR/DR-FACTORY,本來就不納入退稅。
  - B/L Date 一定有值(Steve):拿掉 §2.4、T2、T6 裡 B/L Date 是 NULL 的規則與測試。12-02 那一版附錄裡「B/L Date 是 NULL 時退稅率也當成取不到」那條預設跟著作廢。
  - 拿掉手動作廢退稅單:T9 的 Void 按鈕、`POST TaxRefund/Void`、`TaxRefundService.Void`(T9 第 4 點步驟重新編號);§2.3 狀態表、§2.3「永遠不會退稅的 BOL 用作廢排除」、§2.7 凍結表、T3 視窗工具列、T4 附件「作廢後重建」、T8 測試第 8 步、§6 第 11 條、§7 一起改。作廢申報批次保留。理由:手動作廢源自 Phase 5 設計稿把大胖子表一筆內銷庫存轉倉當成轉內銷實例,會計參考檔沒有其他這種資料。
  - 「重算後一張發票都不納入」先不處理(§7)。T7 怎麼測第 4 步的 SQL 作廢手法保留,情境改寫成模擬排程還沒建單的 BOL。
  - 影響:Will 已做的 T1 `InitialOption` 回傳與設定格式、T2 的 `CreateByBLDate`(加 NOT EXISTS、回傳拿掉重算張數、400 不比對)要改,另加 `CheckDrafts` 與 T11。
- 2026-12-02 14:30:依 Will〈T1、T2 完成回報與提問〉第四節改寫(Steve 2026-12-02 在退稅討論對話逐項決定,同日同意本包的改法)。提問檔:`D:\JIRA\【PBSCC-6714】Payment Mgmt -Tax Refund\Others\20261202_T1T2完成與提問\T1T2完成與提問.md`。
  - 資料不全照樣建單並提醒:原本「BOL 缺 B/L Date」「取不到退稅率」是略過原因(T2 第 4 點第 8 步),和 §2.4「查不到付款條件存 NULL」的做法不一致;改成一律照建單,算不出來的欄位存 NULL(§2.4)。Will 另外加的略過原因「取不到增值稅率」同樣改成照建單;「BOL 缺出口公司」不寫進規格(Steve:不會發生),防護留不留由 Will 決定。`TaxDivisor`、`RefundAmountExpected`、發票快照的 `RefundAmount` 改成可以是 NULL(§2.2)。提醒放兩處:BOL 清單警示色(§2.9 第 4 條、T3)、上傳申報表預覽的提醒清單(T6),都不擋入帳。草稿重算時補上值,入帳後不補。
  - 拿掉手動排除:刪 `TaxRefundService.ExcludeInvoice` 與 `POST TaxRefund/ExcludeInvoice`(T2 的 Controller 由三支改兩支)、T4 的 Exclude/Include 按鈕與「可否排除」旗標;§1、§2.3 狀態表、§2.7、T5、T9、§6、§7 提到排除發票的地方一起改。重算改成每張發票照目前條件重判,符合是 1、不符合是 −1(原寫法:使用者手動排除的維持排除)。理由:手動排除來自早期設計稿(Phase 5 做法 B,還有到票日的那一版),沒有業務依據。
  - 把 Will 自行決定、Steve 同意的做法寫進規格:轉艙同一張原進倉 PO 加同一個品項對到多張原進倉工廠發票,原進倉 CAP# 與換算後單價都相同時取發票號最小的一張(T2 第 4 點第 4 步);`Default4VAT`、`Default4ERAD` 的換算與查不到時是 NULL、同一天兩筆 `TaxRate` 取 `StartDate` 最晚的一筆(§2.4)。增值稅率的日期與 `Default4ERAD` 取執行當天,工作包 D §2.2 原本就這樣寫,這次只在本文點明。
  - 訊息用英文(§2.10):和現有 Web API 一致,用字由 Will 決定。
  - 撰寫時補的預設,Steve 沒有逐項裁定:應退稅額是 NULL 時 `DifferenceAmount` 存 NULL、不套差異底色;加總時 NULL 的不計;退稅率與應退稅額都是 NULL 時畫面不顯示「多種」;B/L Date 是 NULL 時退稅率也當成取不到;任一張發票算不出應退稅額時,整張退稅單的應退稅額是 NULL。
  - 影響:DEV 上 T1 已建的 `C_PM_TaxRefund`、`C_PM_TaxRefund_Invoice` 要把上面三個欄位改成可以是 NULL;T2 已做的 `ExcludeInvoice` 端點要刪。C 包報表的 S、X 欄遇到這種單會是空白。
- 2026-12-02 14:23:唯一索引的名稱前綴由 `UX_` 改成 `IX_U_`,照公司的 .NET 撰寫規範(Steve 2026-12-02 定,Payment Mgmt 範圍全部一起改;原本的 `UX_` 是寫文件時自己取的,沒有依據;Will 在 PBSCC-6714 T1、T2 的提問指出)。本檔改的是§2.2、T1 的建表說明與測試:`IX_U_C_PM_TaxRefund_Param_Company_Cur_From`。DEV 已經用舊名建好的索引要改名。雲端硬碟的 Table Schema 同步修改。
- 2026-12-01 18:51:拿掉到票日與退稅狀態 200(待確認 CheckList 第 11 項;Steve 2026-11-24 定到票日改存 AP 工廠發票層、由工作包 F 負責,2026-12-01 同意本包的改法清單)。
  - 狀態:退稅單剩 100 草稿、400 已退稅、0 作廢;100 入帳登錄直接到 400,作廢批次一律回 100。`TaxRefundStatusEnum` 拿掉 200(`InvoicesReceived`)。發票快照 `Status` 由「0 未到票、1 已到票、−1 排除」改成「1 納入、−1 排除」(`TaxRefundInvoiceStatusEnum`:`Included = 1`、`Excluded = −1`)。
  - 欄位:`C_PM_TaxRefund` 刪 `InvoicesAllReceivedOn`;`C_PM_TaxRefund_Invoice` 刪 `PaperInvoiceReceivedOn`。雲端硬碟的 Table Schema 同步修改。
  - 方法與端點:拿掉 `TaxRefundService.MarkInvoiceReceived` 與 `POST TaxRefund/MarkInvoiceReceived`;`GetDetail` 拿掉「可否編輯到票日」旗標;作廢重建不再帶到票日;`RegisterRefund`、`Void` 只限 100;`RollbackRefund` 一律回 100。
  - 影響(已提醒 Steve):凍結點由「200 起」改成「400 起」。草稿在入帳前都會被重算:補建同一區間或按 Recalculate 時,工廠發票、退稅率、付款條件的異動都會反映到應退稅額與預計退稅日,直到入帳(400)才固定;原本是發票到齊(200)就固定。大胖子表 S、T 欄在入帳前可能跟著變。
  - 改到:抬頭「阻擋」、§1、§2.1(刪名詞「到票日」)、§2.2、§2.3、§2.4、§2.7、§2.8(第 11 項、#14)、§2.9 第 1 條、§3、T2(第 8、10 步與怎麼測第 10 步)、T3 怎麼測第 8 步、T4(七段都改;要改的地方原第 4 步刪除、後面步號順延;怎麼測原第 2、3、7 步刪除、改成排除發票的測法,步號順延)、T5、T6 怎麼測第 14 步、T7、T8(未退稅額的 SQL 兩處)、T9、T10、§5(刪 AA 一列、加一點 AA 不從本包取)、§6(原第 6 條刪除,後面條號順延;T3 與原第 10 條引用的條號跟著改)、§7(加工廠到票日期一條)。
  - 退稅 8 張表放 CAPBARBELL 維持原寫法(Steve 2026-12-01 定:本包讀的資料都在 CAPBARBELL,工作包 C 也在 PBSC Web API 直接 JOIN),沒有改。互動雛型沒有到票日與 200 狀態,不用改。
- 2026-11-25 09:01:§7 第 2 條刪掉「U/V 欄『補登值』的欄頭說明」(交付工作包 C 前的全面檢查,Steve 2026-11-25 同意:照建議全部改)。這是舊設計的殘留:批次補登入帳已在改版時拿掉,現行本文與工作包 C 都沒有 U、V 欄的補登值。其他內容沒有改;到票日與退稅狀態 200 的修改不在這一筆。
- 2026-11-24 17:08:四個後續問題的決定(Steve 2026-11-24 在退稅討論對話,對四個後續問題都選了建議的做法:參數表加幣別欄、`Currency` 改 varchar(30)、幣別測試改用單元測試、轉艙金額補上匯率)。資料表欄位說明(雲端硬碟 Table Schema)的 `C_PM_TaxRefund`、`C_PM_TaxRefund_Param` 已先改好,本文與它對齊;參數表索引的名稱 `UX_C_PM_TaxRefund_Param_Company_Cur_From` 與該處相同。
  - 一、參數表加幣別欄:`C_PM_TaxRefund_Param` 加 `Currency` varchar(30);唯一索引由 `(ExportCompany, EffectiveFrom)` 改成 `(ExportCompany, Currency, EffectiveFrom)`,篩選條件 `Status = 1` 不變。取參數由「這家出口公司今天生效的那一筆」改成「出口公司與幣別都相同、今天生效的那一筆」;`DiffTolerance` 的單位由「這家出口公司退稅單的幣別」改成「這一列的 `Currency`」,`DelayDays` 跟著同一列;查不到時那個幣別不上底色並提示「尚未設定退稅參數」。改到:
    - §2.2 參數表的說明、範例資料(加一列 `C_PM_TaxRefund_Param`);§2.8 #21 與延遲天數兩列;§2.9 最後一段改寫成「怎麼取」的條列(含上傳預覽用申報表的幣別);§3 上線前置的參數初值。
    - T1:建表步驟寫明兩個 `Currency` 的長度與參數表索引的名稱、鍵欄;怎麼測第 2 步加兩段 SQL(原本寫「最後一段」的地方改成「第四段」)。T2 怎麼測第 1 步:DEV 先放的那一筆參數加 Currency RMB。
    - T3:使用者看到什麼(Tax Refund Setting、底色);第 4 點第 4 步 `GetParams`(每筆帶幣別,另帶可選的幣別清單)、`GetCurrentParam(exportCompany, currency)`、`CreateParam`(同公司同幣別同生效日已存在回失敗訊息)、`UpdateParam`(幣別與生效日不能改);第 5 步 `List` 的回應改成查詢結果有幾種幣別就帶幾組參數;第 7 步前端;怎麼測第 6、7 步與新增的第 12 步;背景。
    - T6:使用者看到什麼的容許值那一條;`TaxRefundDeclarationPreviewModel` 加 `DiffTolerance`、`Preview` 取值;怎麼測新增第 15 步;背景。T7:使用者看到什麼的底色那一句、怎麼測新增第 11 步。
    - T8:使用者看到什麼的底色那一條;`GetMonthSummary`、`GetMonthBatches` 拿掉 `delayDays` 參數,延遲天數改在查詢裡依出口公司與幣別取;`GetMonthSummary` 的回應帶各幣別的參數;前端;怎麼測第 10 步加一項。
    - T10:補款視窗差異的底色、`TaxRefundSupplementListModel` 加 `DiffTolerance`、`GetSupplements`、前端;資料範例與怎麼測第 13 步寫明是哪一筆參數。
    - §5 給 C 的「底色參數」那一列(C 取參數要有出口公司與幣別兩個條件)與下方說明;§6 第 1、7、15 條。
  - 二、`Currency` 改 varchar(30):`C_PM_TaxRefund.Currency` 由 varchar(10) 改成 varchar(30),參數表的 `Currency` 同長度。依據是正式站的欄位定義(2026-11-24 查,結果檔 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\run-sql\20261124_163838_taxrefund-currency-collen.txt`):`PO_INVOICE_HEADER.FOREIGN_CURRENCY` 是 varchar(30)、`Ref_Currency` 是 varchar(5),結果檔與指示寫的相同。改到抬頭的查證標記、§2.2(欄位表、表下新增一點說明)、T1(建表步驟、查來源欄位的 SQL、怎麼測第 2 步)、§6 第 1 條。
  - 三、幣別測試改用單元測試:T2 怎麼測第 12 步原本用 SQL 暫時改 DEV 的 `PO_INVOICE_HEADER.FOREIGN_CURRENCY`,測「同一張 BOL 兩種幣別被略過」與「整張 BOL 都是另一種幣別照樣建單」;兩項都改成用假資料的單元測試,不改 DEV 的 PBSC 既有資料。改到:
    - T2 第 4 點第 2 步(幣別的判斷寫成不碰資料庫的純方法 `TaxRefundCurrencyHelper.ResolveCurrency`;測試程式放哪裡由負責人決定、在完成回報說明)、第 8 與 10 步(呼叫它)、不要做的事(加一條)、怎麼測第 12 步(改寫,附假資料表)、背景;§2.10(單元測試那一句、Service 那一列加 `TaxRefundCurrencyHelper`)。
    - 另外兩處同樣為了測幣別而改工廠發票的步驟一併改:T6 怎麼測第 14 步第二項、T7 怎麼測第 10 步第二項(原本「照 T2 怎麼測第 12 步的做法把納入發票全部暫時改成 `USD`」)。配合這兩處,T6 第 4 點第 8 步把代碼 7 的比較寫成純方法 `TaxRefundCurrencyHelper.CheckDeclarationCurrency`,T7 `RegisterBatches` 第 4 步呼叫它。
    - §6 第 2、9、10 條註明哪幾項用單元測試確認。
    - 沒有動的測試步驟:暫時改本包自己的表(`C_PM_TaxRefund.Currency`、參數的 `Status`、測試單的日期與金額)的步驟,以及與幣別無關的既有步驟。
  - 四、轉艙金額補上匯率:轉艙列的單價由「原進倉工廠發票單價」改成跟一般發票同一個算法,`CAST(UNIT_AMT * Ref_Exchange_Rate AS DECIMAL(16,8))`(原進倉工廠發票的 `Ref_Exchange_Rate`),乘這張 BOL 的出貨數量後逐列四捨五入到小數 2 位。改到 §2.4 轉艙那一條(改成條列,補上查證腳本用原始單價、沒有乘匯率的說明)、T2(資料範例、第 4 點第 4 步 `GetTransferLines` 回傳換算後單價與金額怎麼算、不要做的事加一條、怎麼測第 6 步、背景)、§6 第 2 條。
  - 指示沒有、本次補上的細節:
    - 提示文字:查不到參數時,「尚未設定退稅參數」後面帶出幣別代碼(例如「尚未設定退稅參數:USD」)。同一個畫面可能有兩種幣別、只缺其中一種,不帶幣別看不出缺哪一個。
    - Tax Refund Setting 新增參數時,幣別用下拉、不讓使用者自己打字;選項是這家公司沒作廢的退稅單用到的幣別加上已有參數的幣別,由 `GetParams` 一起回傳。既有參數的幣別與生效日不能改。
    - 容許值怎麼送到畫面:BOL 清單(`List`)與查詢頁第一層(`Summary/Month`)的回應一種幣別帶一組參數;上傳預覽與補款視窗各在回應類別加 `DiffTolerance`。
    - T8 的延遲天數改在 SQL 用 `OUTER APPLY` 取,條件與 `GetCurrentParam` 相同;兩個 Repository 方法拿掉 `delayDays` 參數。
    - 純方法的類別名稱、方法名稱與位置;T2 的假資料 7 組;T2 怎麼測第 12 步另加一項「在本包新增的後端程式搜尋字串 `RMB`」,用來確認程式沒有寫死人民幣(原本靠 DEV 上「整張都是另一種幣別照樣建單」那一項順帶確認)。
    - 轉艙:「一組 PO 加品項對到多種單價」比的是換算後單價;T2 怎麼測第 6 步的核對 SQL 多帶 `Ref_Exchange_Rate`,寫明匯率不是 1 時怎麼跟查證腳本比,以及逐列四捨五入與腳本先加總再取位可能差幾分錢。
    - T1 查來源欄位的 SQL 多查 `FOREIGN_CURRENCY`、`Ref_Currency`,確認 DEV 的長度沒有超過 30。
    - 新增的測試步驟都加在各 Todo 怎麼測的最後(T3 第 12 步、T6 第 15 步、T7 第 11 步),既有的條號、步驟編號、代碼都沒有重排。
  - 與指示寫法不同的地方:指示寫「正式站目前工廠發票的匯率全部是 1」。§2.4 那次查證的範圍是三家出口公司 B/L Date 在 2024-11-01 以後的 BOL 底下的工廠發票,沒有另外挑出原進倉工廠發票來看;本文寫明這個範圍,並標成推導。
  - 沒有改的文件:工作包 C 是另一位負責人的文件,T7 有兩處(底色規則的引用、怎麼測第 3 步的「E 的延遲天數參數」)要跟著寫明取參數帶幣別,原文與建議文字已回報 Steve。雲端硬碟 Table Schema 的 `C_PM_TaxRefund_Invoice` 補充說明第 3 點仍寫「轉艙 = 出貨數量 × 原進倉工廠發票單價」,沒有寫乘匯率,已回報 Steve。
  - 沒有動:出口起算付款日、Z 欄、分工總表 §2.11 相關文字;程式位置照現行寫 PBSC。
- 2026-11-24 16:35:幣別依發票、不寫死人民幣;拿掉 4 個多存的欄位(Steve 2026-11-24:「幣別不要固定寫死 RMB」「如果未來擴展不同國家的供應商才不會卡死」;看過退稅討論對話整理的 11 條改法清單後回「照建議改」)。資料表欄位說明(雲端硬碟 Table Schema)已先照同一份清單改好,本文與它對齊。正式站查證(2026-11-24):腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\PBSCC-6714_查證_工廠發票幣別分布_正式站.sql`,結果檔 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\PBSCC-6714_查證_工廠發票幣別分布_正式站_結果.txt`;`PO_INVOICE_HEADER` 主鍵的查詢結果 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\run-sql\20261124_155741_taxrefund-invoice-currency-invno.txt`。
  - 一、幣別依發票(清單第 1～8 條):
    - 建單:原本 `C_PM_TaxRefund.Currency` 固定 `RMB`、「本包只處理人民幣,幣別不是人民幣的 BOL 不建單」;改成存納入發票的幣別(判法就是 §2.4 原有的規則),同一張 BOL 的納入發票有兩種以上幣別才不建單,略過原因由「幣別不是人民幣」改成「發票幣別不一致」。改到 §1、§2.1 三個金額、§2.2 `Currency` 的說明與範例資料、§2.4 幣別那一條(加正式站查證與「不能只看 `Ref_Currency`」)、§2.8 #8、T2(資料範例;第 4 點第 2 步由「在 DEV 查幣別寫法,有兩種以上寫法就交 Steve」改成引用正式站查證;第 3、4、8、10 步;不要做的事;怎麼測第 12 步;背景)、§6 第 2 條、§7。
    - 上傳申報表:§2.5 加一段「申報表的幣別」(寧波、天津都是人民幣,格式對應的幣別由程式定義);§2.2 `C_PM_TaxRefund_DeclFormat` 的說明補一句;§2.3 對應結果加代碼 7「退稅單幣別與申報表不同」(既有的 0～6 不動);§2.8 加「申報表的幣別」一列、「對到的 BOL 還沒有退稅單」那一列補一句;T6(使用者看到什麼、第 4 點第 4、5、8、9、10 步、不要做的事、怎麼測第 14 步、背景);T7(`RegisterBatches` 第 1、4 步、不要做的事、怎麼測第 10 步);§6 第 9、10 條。
    - 畫面的金額欄:欄名原本寫死「(¥)」,附錄以前共 27 處,全部改成「(幣別)」;T3 第 2 點加共通規則「金額欄的幣別」,T4、T6、T7、T8、T10 引用它。改到 T3(BOL 清單視窗的欄位、`GetList` 加選填條件 `Currency` 並回傳 `Currency`、前端共用函式、不要做的事、怎麼測第 11 步、背景)、T4(使用者看到什麼、`GetDetail`)、T6 與 T7 的欄名、T8(月份列、合計列與工具列的合計文字依幣別分開;兩個回應類別加 `Currency`、`GetMonthSummary` 依幣別分組、`GetMonthBatches` 加幣別條件、前端、不要做的事、核對 SQL、怎麼測第 2、10 步、背景)、T10(欄名、`TaxRefundSupplementListModel` 加 `Currency`、怎麼測第 1 步)、§2.9 第 5 條補一句、§6 第 7、11 條。互動雛型沒有改:三家出口公司都是人民幣,雛型畫面上的 ¥ 就是人民幣的顯示。
    - 差異容許值的單位:§2.2 `C_PM_TaxRefund_Param.DiffTolerance`、§2.8 #21、T6 背景,由「人民幣」改成「這家出口公司退稅單的幣別」;初值不變。
    - §5 給 C 的對照表加一列「S、W、X 的幣別」,底色參數那一列註明單位。
  - 二、拿掉 4 個欄位(清單第 9、10 條;彙總類的欄位這次沒有動):
    - `C_PM_Close` 拿掉 `Status`:不做反關帳,原本的值只會是 1;最新關帳日 = 這家出口公司最大的 `ClosingDate`。改到 §2.2、T1 怎麼測第 2 步、T5(`GetLatestClosingDate` 拿掉 `Status = 1` 的條件、不要做的事、核對 SQL)、T10 怎麼測第 9 步(測完的清理由「把那一列關帳改成 `Status = 0`」改成刪掉那一列)、§6 第 8 條。
    - `C_PM_TaxRefund_Invoice` 拿掉 `VendorNo`、`OriginCapNo`、`InvoiceDate`:三個值都用 `INV_NO`(`PO_INVOICE_HEADER` 的主鍵,只有這一欄)串 `PO_INVOICE_HEADER` 即時取,`VENDOR_NO`、`VENDOR_NAME`、`INVOICE_DATE` 直接取;原進倉 CAP# 再以那張發票的 `BOL_NO` 串 `PO_BOL` 取 `EXPORT_REFERENCE`。改到 §2.2(開頭「同來源」由四種欄位改成三種、表、表下新增兩點說明、範例資料)、§2.4 轉艙那一條、T1(查來源欄位型別的 SQL 少一個欄位、怎麼測第 2 步)、T2(資料範例、第 4 點第 3、4、8 步、怎麼測第 6 步)、T4(使用者看到什麼、`GetByRefund` 寫明兩段 JOIN 與多取的欄位、不要做的事、怎麼測第 1、7 步、背景)、§5 工廠發票層的說明、§6 第 2、5 條。`C_PM_TaxRefund_BatchLine.InvoiceDate`(申報表的开票日期)是另一張表的欄位,沒有動。
  - 轉艙列 `INV_NO` 存什麼:改之前的本文已經寫明是原進倉工廠發票的發票號(§2.2 `SourceType` 1 是「原進倉工廠的發票」、§2.4「依原進倉工廠發票分列存進快照」、T2 第 4 點第 4 步 `GetTransferLines` 回傳「原進倉工廠發票 `INV_NO`」、§5「轉艙的列是原進倉工廠的發票」),查證腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\查證_轉艙列取法_集合式查詢_正式站.sql` 步驟 3 取的也是原進倉 BOL 底下 `TYPE = 'FACTORY'` 的 `PO_INVOICE_HEADER.INV_NO`。所以原進倉 CAP# 照「用 `INV_NO` 串回去取」寫,沒有留待確認的段落。
  - 與清單不同的地方:
    - 清單寫 `Ref_Currency` 有 33,055 張是 `USD`;結果檔加總是 34,055 張(7,875 + 24,088 + 2,092),加上 529 張 `RMB` 才等於總數 34,584。本文照結果檔寫 34,055。其他數字與結果檔相同。
    - 清單寫寫死的「(¥)」有 20 處;附錄以前實際是 27 處,全部改了。
  - 清單沒有、本次補上的細節:
    - 代碼 7 的檢查位置:放在 `CheckBOL` 的最後一關(3 → 4 → 5 → 6 → 7 → 0),因為要先知道這張 BOL 的退稅單是哪一張、或補建會得到什麼幣別。提示文字「退稅單幣別({退稅單幣別})與申報表幣別({申報表幣別})不同,不能對應」。申報表的幣別寫在讀檔介面的唯讀屬性 `Currency`(一種格式一個類別,各自定義);`CheckCapNo` 要用的申報表幣別由後端依這家公司的格式自己取,不由前端傳;確認入帳時在交易內補建後再比一次。
    - 轉艙列的幣別照原進倉工廠發票判斷,`GetTransferLines` 多帶判斷幣別用的三個欄位;`Recalculate` 重新判斷幣別,納入發票變成兩種以上幣別時回失敗訊息。
    - 金額欄的寫法與分組:欄名寫成「(幣別)」;同一個表格有兩種以上幣別時欄名不標幣別、每一列各標,小計與合計一種幣別一組。查詢頁第一層的月份列也依幣別分列(清單只寫合計依幣別分開;月份列不分的話,同一列會把不同幣別加在一起),BOL 清單視窗從第一、二層打開時帶該列的幣別。
    - 測試:T2 怎麼測第 12 步多測一項「整張 BOL 都是另一種幣別時照樣建單」(只測兩種幣別被略過,測不出程式有沒有寫死人民幣);T1 怎麼測加查兩張表的欄位;T5 核對 SQL 加一段各公司的最新關帳日。
    - §7 加兩條:不做幣別換算;人民幣以外的申報表格式要另加讀檔類別。抬頭的查證標記補一句這次的正式站查證。
  - 沒有改的文件:分工總表只在 §2.2 列出表名,沒有提到這 4 個欄位,也沒有「只處理人民幣」的寫法。工作包 C 的 T7 第 2 步有兩處引用 `VendorNo`、`OriginCapNo`,這次沒有改,原文與建議文字已回報 Steve。
  - 沒有動:出口起算付款日、Z 欄、分工總表 §2.11 相關文字;程式位置照現行寫 PBSC。
- 2026-11-24 15:34:與分工總表 §2.12 對齊(Steve 2026-11-24 同意改;待確認 CheckList 第 50 項)。分工總表 §2.12 同日已寫明 DEV 的 PBSC 站台與 PBSC Web API 位址,並定 C、E 新的前端 repo 由 Will 自行建立,本文有四處還是舊寫法:§2.10 前端第一點(原寫 repo 名稱與站台網址「動工前向 Steve 拿」)、§3(原寫開工前由 Steve 提供前端 repo 名稱與測試站台網址、DEV 的 PBSC 站台位置、PBSC Web API 的 DEV 設定值)、T3 第 4 點第 1 步的前提(原寫「§3 的前端 repo 與網址已拿到」)、T3 第 4 點第 8 步(原寫「值填 §3 拿到的測試站網址」)。改成:前端 repo 與測試站台網址由 Will 自行處理;DEV 的站台位置指向分工總表 §2.12;向 Steve 拿的只剩 PBSC Web API 的 DEV 設定值。業務規則與程式做法沒有改。
- 2026-11-24 15:23:補款的三點調整(Steve 2026-11-24 在退稅討論對話選定:拿掉 4 個欄位;補款金額不擋、靠底色提示;日期不能晚於今天,入帳日也一起擋)。依據:互動雛型第 26 版(`D:\Claude Cowork\BQL\Payment Mgmt\docs\雛型-退稅入帳登錄.html`)。
  - 拿掉 4 個欄位(都能從別的資料算出來):`C_PM_TaxRefund` 拿掉 `SupplementAmount`、`LastSupplementDate`;`C_PM_TaxRefund_Supplement` 拿掉 `BOL_NO`、`ExportCompany`,索引只留 `TaxRefundUID`(原本另有 `(ExportCompany, ReceivedDate)`)。BOL 與出口公司用 `TaxRefundUID` 串回退稅單取;補款合計、最近補款日查詢時從補款表加總、取最大值。實際退稅額 = 名下明細實際退稅金額加總 + 有效補款合計,新增或取消補款時在同一個交易內重算 W、X。改到的地方:
    - §2.1 實際退稅額、補款兩個名詞;§2.2 兩張表的欄位、索引與說明、範例資料;§2.7 表下加一句(凍結用的出口公司取退稅單的)。
    - T7 第 4 點 `RegisterBatches` 第 4 步拿掉「兩欄是 NULL」;T9 第 4 點 `VoidBatch` 底下「兩欄已經是 NULL」那一句改寫。
    - T10:資料範例;Repository 方法 `UpdateSupplementTotals` 改名 `RecalculateActualRefund`,只重算 W、X;`GetSupplements` 的補款合計改成清單加總;`AddSupplement` 新增補款列只寫 `TaxRefundUID`;`CancelSupplement` 的凍結檢查改用退稅單的出口公司;T3 `GetList`、T4 `GetDetail` 的補款合計與最近補款日改成查詢時算(`GetList` 回應的屬性叫 `SupplementTotal`、`LatestSupplementDate`);前端補款欄改看 `SupplementTotal`;不要做的事加一條(不另存這四個值);怎麼測的核對 SQL 改成直接加總補款表,另加一段查兩張表的欄位;背景。
    - §5 對照表 V、W 兩列與下方說明;§6 第 16 條。
  - 補款金額不設上限:補超過少收的差額時不擋,差異變成正數,超過容許值照 §2.9 上底色。改到 §1、§2.2 補款表 `Amount` 的說明、§2.8「CheckList 第 9 項」那一列、T10(使用者看到什麼、資料範例、`AddSupplement` 第 5 項、不要做的事、怎麼測第 13 步、背景)、§5 下方說明、§6 第 16 條。
  - 日期不能晚於今天(伺服器日期,等於今天可以):
    - 補款日(T10):使用者看到什麼的檢查順序、`AddSupplement` 加第 4 項(原第 4～6 項順延為 5～7)、前端檢查、不要做的事、怎麼測第 2 步。訊息「補款日不能晚於今天(今天的日期)」。
    - 申報日、入帳日(T7):使用者看到什麼、`RegisterBatches` 第 2 步、前端、不要做的事、怎麼測第 1 步與新增的第 9 步、背景。訊息「申報日、入帳日不能晚於今天(今天的日期),共 N 個批次」。
    - §1、§2.1「兩個事件」、§2.2 批次表與補款表的日期說明、§2.8 新增一列「使用者填的日期不能晚於今天」、§6 第 10、16 條。
  - 指示沒有、本次補上或調整的:
    - T10 怎麼測原本用 2026-12 的補款日與關帳日,在那些日期到來以前測會被「不能晚於今天」擋下,所以改成入帳日 2026-11-05 之後、不晚於本次修訂日的日期:補款日 2026-12-08 → 2026-11-10、2026-12-20 → 2026-11-17、2026-12-11 → 2026-11-13、2026-12-09 → 2026-11-11,關帳日 2026-12-10 → 2026-11-12;§2.2 與 T10 資料範例的補款日也跟著改成 2026-11-10。T7 怎麼測既有的日期都在本次修訂日以前,沒有改。
    - 後端 `RegisterBatches` 的順序:第 1 步(重跑預覽與 CAP# 檢查)維持在日期檢查之前,所以直接打 API 時 CAP# 的錯會比日期的錯先回;畫面上的順序照雛型(入帳日、申報日、不能晚於今天、CAP#)。第 2 步內的順序是必填、不能晚於今天、入帳日不能早於申報日(最後一項雛型沒有,是本文原有的後端檢查)。
    - 前端比「今天」與入帳日的預設值,寫明用 API 回傳的伺服器日期(`InitialOption` 或 `List` 的回應);後端一律自己取伺服器日期。雛型用的是瀏覽器時間,這一點照 §2.9 做。
    - §2.2 批次表 `ReceivedDate` 的說明順手補上既有規則「不能早於申報日」。
  - 分工總表沒有改:它只在 §2.2 列出表名,沒有提到這 4 個欄位。
- 2026-11-24 14:44:新增少收後補款(待確認 CheckList 第 9 項。使用者回覆:稅務局要求補件後如果有補退款,就補 key 進系統;沒有補退的,最後只能認列差異。Steve 2026-11-24 定案,實際退稅日維持批次入帳日;同日同意退稅討論 session 整理的 14 條改法清單「照清單改」後才改)。依據:互動雛型第 25 版(`D:\Claude Cowork\BQL\Payment Mgmt\docs\雛型-退稅入帳登錄.html`)。
  - 資料表七張改八張:新增 `C_PM_TaxRefund_Supplement`(補款,一筆一列,掛在退稅單底下)。`C_PM_TaxRefund` 加 `SupplementAmount`、`LastSupplementDate`,`ActualRefundAmount` 的說明改成「名下明細實際退稅金額加總 + `SupplementAmount`」。連帶改抬頭範圍、§2.2(含範例資料)、§2.10(Repository 加 `TaxRefundSupplementRepository`、資料類別八個、nvarchar 參數的欄位清單加補款的說明與取消原因)、T1(要做什麼、使用者看到什麼、建表腳本、資料類別、Repository、怎麼測的張數、背景)、§5 新增檔案清單、§6 第 1 條。
  - §2.1 加名詞「補款」、實際退稅額的定義帶上補款、`Tax Refund Manager` 的用途加取消補款;§2.3 狀態 400 那一列加新增與取消補款;§2.6 差異帶上補款;§2.7 凍結表加新增補款、取消補款兩列(歸屬日是補款日);§2.8「CheckList 第 9 項」那一列由「本項還沒定:一個批次只登錄一次入帳」改寫成補款的做法,#14 不變。
  - 新增 T10「少收後補款:新增、取消補款」:`TaxRefundService` 加 `GetSupplements`、`AddSupplement`(只限 400、`Tax Refund User` 可做、照補款日檢查凍結)、`CancelSupplement`(`Tax Refund Manager`、原因必填、照補款日檢查凍結);Controller 加 `Supplement/List`、`Supplement/Add`、`Supplement/Cancel`;前端 BOL 清單視窗的補款欄、補款視窗、退稅單明細頁的補款區塊。這個 T10 與 2026-11-17 移除的舊 T10「分錄紀錄與會計輸出」無關,只是用了同一個編號;補款不產生分錄。
  - T9:`VoidBatch` 加一道檢查,批次裡任一張單還有有效補款就回失敗訊息、要先取消補款;怎麼測加第 7 步。T3:BOL 清單視窗的欄位加「補款(¥)」。T8:改完使用者看到什麼加註第一、二層的金額含補款、日期仍是批次入帳日。§5:給 C 的對照表 W、X 加「含補款」,V 寫明是批次入帳日。§6:加第 16 條(對應 T10 與 T9 的擋法)。§7:「少收後補退的做法等待確認 CheckList 第 9 項」改成指向 T10。
  - 清單沒有、本次補上的細節:
    - 新表的型別(清單只列欄名):`ReceivedDate` date、`Amount` decimal(18,2)、`Remark` nvarchar(500)、`Status` int、`CancelReason` nvarchar(500) NULL;登錄者用 `CreatedBy`、取消的人與時間用 `ModifiedBy`、`ModifiedOn`,不另加欄位。沒有有效補款時 `SupplementAmount`、`LastSupplementDate` 存 NULL。
    - T10:重算寫成共用的 `TaxRefundRepository.UpdateSupplementTotals`(一律重新加總,不用原值加減);回應類別 `TaxRefundSupplementModel`、`TaxRefundSupplementListModel`;T3 的 `GetList`、T4 的 `GetDetail` 回應補欄位;金額四捨五入到小數 2 位;後端多兩個清單與雛型都沒有的訊息「已退稅的單才能登錄補款」「這筆補款已經取消」;退稅單明細頁的補款清單唯讀,新增與取消都在補款視窗做。
    - T9:有效補款的查法 `TaxRefundSupplementRepository.GetActiveCapNosByBatch`,失敗訊息帶出還有補款的 CAP#;不要做的事加「作廢批次時不要順手取消補款」。
    - 為了前後講法一致而改的:§1 加一條補款的說明、關帳那一條加補款;§2.8 #20 的實際退稅額帶上補款;T7 第 4 點寫明入帳當下還沒有補款、怎麼測第 2 步最後一段 SQL 註明是沒有補款時的核對;§5 寫明 C 讀 W、X 的寫法不用改;§6 第 10 條註明是入帳當下、第 13 條的中文欄位加補款的說明與取消原因。
  - 與清單字面不同:清單寫 §6「加一條」,本次加在最後當第 16 條,原有條號不動(T3 第 8 步引用的第 15 條不必改)。清單寫作廢批次的訊息是「先取消補款」,本文寫成「這個批次有單還有補款,請先取消補款:{CAP# 清單}」。
  - 退稅做在 PBSC 或 AP 還沒定案;本次程式位置照現行寫 PBSC。
- 2026-11-24 14:18:支援天津稅務局的申報表格式、新增申報表格式對照表(Steve 2026-11-24:申報表格式依出口公司;同日同意退稅討論 session 整理的 17 條改法清單後才改)。依據:互動雛型第 24 版(`D:\Claude Cowork\BQL\Payment Mgmt\docs\雛型-退稅入帳登錄.html`)、雲端硬碟 Table Schema 資料夾的七份試算表、Rita 提供的天津原檔(`D:\Claude Cowork\BQL\Payment Mgmt\From Rita\`)。
  - 資料表六張改七張:新增 `C_PM_TaxRefund_DeclFormat`(初值 NBCP-E 用 NB;TJZYJ-E、DJCP-E 用 TJ)。`C_PM_TaxRefund_Batch` 加 `DeclFormat`、`TaxpayerName` 改可為 NULL、`DeclaredAmount` 的說明由「表頭申報退稅額」改成「明細可退税额加總,寧波格式另外跟表頭核對」。連帶改抬頭範圍、§2.1 申報退稅額與申報表的說明、§2.2、§2.10(Repository 加 `TaxRefundDeclFormatRepository`,資料類別七個)、T1、§5、§6 第 1 條。
  - §2.5 改成兩種格式:原內容歸在「寧波稅務局(NB)」,新增「天津稅務局(TJ)」(2026-11-24 以 NPOI 讀 Rita 原檔查證),報關單號對回 BOL 另立小標(兩種格式相同)。
  - T6:讀檔由一個類別 `TaxRefundDeclarationReader` 改成介面 `ITaxRefundDeclarationReader` 加 `TaxRefundDeclarationReaderNB`、`TaxRefundDeclarationReaderTJ`;預覽先取公司的格式、判斷版面;畫面顯示申報表格式;天津格式不顯示纳税人名称;錯誤條件加沒設定格式、格式不符、天津格式一檔多批次、出口明細退税额與進貨明細可退税额不符;怎麼測加第 10～13 步(第 13 步金額不符是清單外補的)。
  - T7:批次寫入 `DeclFormat`,天津格式 `TaxpayerName` 存 NULL;怎麼測補天津格式。
  - T3:Tax Refund Setting 加申報表格式區塊,新增只開放 `Tax Refund Manager`;`TaxRefundService` 加 `GetDeclFormats`、`GetCurrentDeclFormat`、`CreateDeclFormat`,Controller 加 `DeclFormat/List`、`DeclFormat/Create`。角色檢查用 T5 的 `IsManager()`,T3 排在 T5 之前,所以新增端點在 T5 補上(T5 第 4 點第 1 步同步加一句)。
  - §2.8 加「申報表格式依出口公司」一列;§3 上線前置、§6 第 9、10、15 條、§7 上線前置同步。
  - 清單沒有、本次補上的細節:T1 在 DEV 寫入格式初值(T6 測試要用)與對應的核對 SQL;T6 第 4 點第 2 步試讀套件時一併讀天津檔;T6「不要做的事」加兩條(兩種格式不要寫在同一個類別、不要讓使用者上傳時自己選格式);Tax Refund Setting 的格式既有那筆不能改、要換就新增一筆較晚生效的(清單只列取得與新增)。
  - 退稅做在 PBSC 或 AP 還沒定案;本次程式位置照現行寫 PBSC,搬到 AP 時抬頭範圍、§2.2、§2.10、T1、T3、T6 的位置要再改,業務規則與讀檔規則不受影響。
- 2026-11-23 15:56:交給 Will 在自己的電腦開發前的盤點(Steve 2026-11-23 同意改)。§2 先讀加分工總表 §2.12;§2.10 後端守則改指 §2.12(repo 的 `CLAUDE.md` 不在 git),防重複提交改指樣本的 `CONTRIBUTING.md` 第 2 節。§3:CapMUI 改指 §2.12(用 `bltwcp/capMUI` 的 `v1`);寫明 DEV 的 AEP 庫有同名舊表、清舊表不要動 D 的 `C_PM_ExportInvoiceFactory`;Steve 要提供的加 DEV 的 PBSC 站台位置與 WebApi 設定值;`ExportPaymentDateService` 寫明由 Will 開 PR、Steve 合併(原寫法讀起來像由別人建)。T2 怎麼測:寫明 DEV 的 2024-01 只有 1 張可測、沒有 CA36-011,改用實際月份;T3 怎麼測、§6 第 2 條跟著改。T3 第 8 步:SVN 的 `Web.config` 是正式站設定,原寫「值是 §3 拿到的網址」會把測試站網址寫進正式站設定,改成正式站填正式網址、DEV 另外加;第 9 步寫明 `WebSiteMapRole`。
- 2026-11-18 10:36:照退稅互動雛型第 22 版改寫(Steve 2026-11-18 定案,待確認 CheckList 第 51 項),並併入同日 Steve 對第 42、45、50、52～58、62 項的定案;Steve 2026-11-18 同意這份清單後才改。
  - 互動雛型:頁面改成單一查詢頁三層(出口月份 → 各次申報 → BOL 清單視窗),拿掉 Summary、BOL List、Declaration Batch 三個頁籤;查詢列只留 Company 與年度起訖;第一層加出口報關數、已退稅報關數、Non-Zero 篩選,合計改成查詢範圍一列;第二層原地展開、申報年月與申報批次分兩欄、沒有「第 N 次」與「尚未申報」;BOL 清單沒有狀態欄。上傳預覽加逐列明細、CAP# 欄(帶不出時輸入並檢查)、逐列實際退稅金額(預設等於可退税额)、申報日與入帳日必填。
  - 資料模型:申報與入帳一次登錄。`C_PM_TaxRefund_Batch` 拿掉 `BatchNo`(唯一索引改申報年月加申報批次)、`MatchedAmount`、`UnmatchedAmount`,`ReceivedDate`、`ReceivedAmount` 改必填,狀態改 1、−1;`C_PM_TaxRefund_BatchLine` 加 `ActualRefundAmount`,`BOL_NO` 改必填,拿掉 `MatchStatus`(改成只在預覽回應用的對應結果,代碼重排為 0～6)。退稅單狀態拿掉 300、500、900:原本 300 申報、400 入帳有差異、500 差異確認、900 不退稅轉內銷;現在上傳確認直接到 400,差異不另設狀態,轉內銷拿掉、改用作廢(Steve 2026-11-18)。#20 原本「BOL 層實際退稅額 = 申報退稅額,差額只記批次」改成逐列記實際金額、差異跟著 CAP# 落在 BOL。
  - Todo:T3 改成查詢頁框架與 BOL 清單視窗;T6 改成預覽明細與帶出 CAP#,新增 `CheckCapNo`;T7 改成確認入帳,拿掉批次補登入帳、Assign BOL、Rematch;T8 改用會計月份歸月;T9 只留作廢(100、200)與作廢批次,拿掉確認差異、撤回申報、撤回入帳、轉內銷。T4 的到票日維持,上傳時不再帶入,400 的單可以補填,來源待第 11 項。
  - 第 42 項:轉艙改依原進倉工廠金額算(第 25 項查證過的集合式查詢),快照加 `SourceType`、`OriginCapNo`;原本照倉庫發票算。第 52 項:退稅率改照工作包 D 算 G 的取法逐品項取,分母取增值稅率;`C_PM_TaxRefund_Param` 拿掉 `TaxRate`、`TaxDivisor`,改名底色參數;退稅單與快照的 `TaxRate` 可為 NULL;Recalculate 不再輸入退稅率。第 62 項:排除免費樣品訂單。第 45 項:所有 action 都不標 `[ReadOnlyAllowed]`。第 50 項:選單 C → C.Accounting、角色 `Tax Refund User`、`Tax Refund Manager`,測試帳號、PBSC 站台部署、DEV 舊表與舊程式改由負責人自行決定。第 53 項:`ExportPaymentDateService` 單獨小 PR 先合 master,正式站先建本包的表。第 54 項:上線前置由 Steve 執行,從上線當月的 B/L Date 開始建單。第 55 項:T6 前由 Steve 跑 `CustomNO` 抽查。第 56 項:關帳限 `Tax Refund Manager`。第 57 項:作廢只限 100、200。第 58 項:§2.8 全部標定案,#22 改用會計月份(對照表沒有的月份暫用日曆月)。
  - 程式命名 `PaymentSheet` 改成 `CoverSheetII`(5 處),報表名稱改 CoverSheet II(工作包 C、分工總表同日已改)。
  - 本次自訂、已在清單裡給 Steve 看過的預設:對到的 BOL 沒有退稅單時確認入帳自動補建;上傳時不帶到票日;使用者輸入的 CAP# 存在申報明細、下次同一報關單號直接帶出;一次上傳多批時各批各自一個交易。
  - 另更正 T1 測試「7 張表」為 6 張(T10 移除時漏改)。
- 2026-11-18 10:10:更正今天修訂紀錄的時間。10:25 實為 09:05(原本寫的是估計值,不是實際修改時間;以 git commit 時間為準)。內容沒有改。
- 2026-11-18 09:05:依全面覆盤照事實修正(Steve 2026-11-18 同意修正 C、E),要決定的部分改指待確認 CheckList 題號,沒有改設計。§2.2 範例的出口公司原寫「示意」,申報表纳税人宁波镇华就是 NBCP-E,改成實際值。§2.8:#3、#12 改成定案「只改狀態」(分錄已移除,會計 Q3 已答不紀錄);#19 改成本包內部規則、指第 56 項;退稅率、轉艙、#20(11/11 demo 未反映)、等使用者回覆的各項分別指第 52、42、51、58 項;Summary 的美金欄改成本期不顯示(C 這一期不取美金欄)。T5 背景同步 #19。
- 2026-11-17 14:40:Steve 2026-11-17 決定移除 T10「分錄紀錄與會計輸出」:本包定位是退稅登錄與追蹤,不產生會計分錄;認列時點與科目屬文中的會計作業,不在本包範圍(現行文中匯入檔由 PBSC 的 `CAP_GET_WEN_DATA_BY_EXPORT_TAX_RETURN`、`_TAX_RETURN_TJDC` 產生,出貨週認列)。連帶:刪 `C_PM_TaxRefund_Entry` 表與 `TaxRefundEntryTypeEnum`、`TaxRefundEntryService`、`TaxRefundEntryRepository`,表數改六張、列舉改四個;§2.6 改寫為「本包不產生會計分錄」;§2.7 刪產生分錄列;§2.8 刪 #1、#2、#3 認列金額三列,#3、#12 轉內銷只留 T9;T5、T9 刪分錄相關文字;§6 刪原第 13 條、後面條號前移;§7 改寫分錄那條。原 T10 也規定「有已匯出分錄的單不能撤回」,一併移除。
- 2026-11-17 11:50:§3 出口起算付款日改成「還沒定案」(分工總表 §2.11 同日改為待定案,Steve 2026-11-17:Z 要等 Fizz 跟使用者確認);原寫「只有天數換算是先照做的預設」。另加一條:過了草稿的退稅單不重算 Z,規則若在上線後才定案要另外處理。
- 2026-11-16 11:58:清單欄名 Factories 改成 Invoice Count(顯示的是發票張數,Steve 指出會混淆);T10 補上 EntryType 3 跳過 2 的原因(Phase 5 文件 §四-5)。
- 2026-11-16 11:46:逐節複查後改四處:§2.10 列舉數量與 T1 一致(五個);§3 註明 §2.11 的天數換算還沒定;§5 的 Z 說明改成與分工總表 §2.11 一致(付款條件事後被改時 C 與本包可能不同);§6 第 4 條改成只有 200 以上的單不隨付款條件變動(原寫「既有退稅單都不變」,與 T2 草稿會重算不一致)。
- 2026-11-16 11:17:依架構調整結論(Steve 2026-11-12 定案)整份改版:做在 PBSC、表建在 CAPBARBELL、改用工廠發票、拿掉共用 Payable、Z 與 C 共用、前端照 Shipment Mgmt。改版前的全文在 `D:\Claude Cowork\BQL\Payment Mgmt\docs\PBSCC-6709\_改版前_20261116\PBSCC-6709_工作包E-退稅功能.md`。
- 2026-11-11 09:43:開票(主票 PBSCC-6709,本包子票 PBSCC-6714):檔名與資料夾改成 PBSCC-6709;本文要寫進程式、SQL 腳本與測試資料的票號(註解、`Refernce`、`<%-- … 開始/結束 --%>` 標記、CreatedBy 測試值)由暫用的 PBSCB-XXXX 改成各包子票號。worktree 路徑、分支名、`feature/PBSCB-XXXX` 照舊。
- 2026-11-10 18:37:分工總表 2026-11-10 18:36 版:Steve 決定報表 G～Q、AB、AD、AG 與 GP 改由 C 接(C 讀 D 的表),合併順序改 B → E,之後 C、D 沒有先後。本包範圍不變,只改抬頭的交付階段與阻擋、§5 GP 那條、§7 GP 的歸屬。
- 2026-11-09 17:23:Steve 2026-11-09 決定把「週跨月的截止日參數」納入本期,做法是 B 建會計月份對照表、C 的報表用(分工總表 §2.10)。本包範圍不變:T5 不要做的事、§7 改寫成「凍結不讀它」;§2.8 #22 補上回覆照會計月份時改讀這張表。
- 2026-11-09 15:11:分工總表 §2.3 的 `C_PM_BOL_Payable` 改成主鍵 `UID`、`(BOLUID, PayableUID)` 唯一索引(Steve 裁定新增資料表必備五欄,對照表也不例外),同步改 T2 查詢說明與 §5 對 B 的引用。本包七張表原本就是五欄,不受影響。
- 2026-11-09:初版。依母方針(2026-11-09 10:39 版,含 §二-6、§2.7 老闆原則對照、§2.8 與 §五-2 查詢頁三層、待決 #20～#22)與分工總表(10:55 版)寫成。Steve 已明講 Payment Mgmt 的待決先填預設值、不逐條問;會計未答的 Q1～Q3 依退稅 session 11/09 整理、Steve 同意的「邊做邊調」處理(§2.6)。寫作期間上游文件更新,已併入:
  - 分工總表 10:30 版:一張 Payable 可能對到多張 BOL → §2.1、§2.2、§2.4、T2～T4 加共用 Payable 的查詢與標記;`C_PM_BOL_Payable` 主鍵是 `(BOLUID, PayableUID)`、沒有 `UID`。
  - 母方針 10:34 版:老闆原則 R3 的底色規則、#21 容許值存人民幣 → §2.2 參數表加兩欄、新增 §2.9、T3 與 T7 改用參數;會議紀錄位置改為 `Payment Mgmt\Recap.docx`。
  - 母方針 10:39 版:查詢頁改三層(出口月份 → 申報次 → BOL)、#22 歸月預設 B/L Date → 新增 T8(原 T8、T9 順延為 T9、T10)、§2.2 加 `ExportDate`、§2.9 加第 5 條;出口金額欄來源未定,先不做。
  - 分工總表 10:45 版:報表 AA 欄改讀本包的紙本到票日 → T2 作廢重建帶過到票日、T4 與 §5、§6 寫明;合併順序改 B → E → C → D → 抬頭、T3、§5;`JournalManager.cs`、`PayableModel.cs`、`PayableView`、`PaymentView` 是 A 的檔 → T9、T10、§5 寫明不改;§5 列出本包完整檔案清單。
  - 分工總表 10:55 版:GP 改由 D 計算 → 抬頭、§5、§7 改寫。
- 母方針沒寫到、本版自訂的細節(已一併回報 Steve):
  - 申報批次改由上傳申報表建立,取代母方針 §五-3 第 3 步的「多選退稅單建立批次」;沒對到的報關單號用手動指定 BOL 或重新比對補上。
  - 新增 `C_PM_TaxRefund_BatchLine` 存申報明細;`C_PM_TaxRefund` 新增 `DeclaredRefundAmount`、`HasSharedPayable` 與三個撤回紀錄欄,不建 `DifferenceReasonCode`;`C_PM_TaxRefund_Payable` 新增 `SharedBOLCount`、`PaymentTermDueDays`、`PaymentDueDate`;`C_PM_TaxRefund_Batch` 的 `DeclaredAmount` 改存表頭申報退稅額(母方針 §四-3 原寫退稅單應退稅額合計,改存到 `ExpectedAmount`)。
  - 共用 Payable 在分攤方式定案前照全額計入並標記。
  - 讀 .xls 用 ExcelDataReader 3.7.0,放站台 `App_Code`;capbarbell 查詢也放 `App_Code`,不進 `APObjectFactory`。
  - 納入的 Payable 排除 Void、Reject,其他狀態都納入。
  - 凍結歸屬日:補建、重算、填到票日傳 NULL 不擋;撤回用被撤回事件的日期。
  - 分錄改在匯出時依認列基準產生,產生時不檢查凍結;有已匯出分錄的單不能撤回。
  - 上傳時草稿單的到票日由使用者在預覽視窗填一個日期,套用到沒填到票日的 Payable。
  - 作廢後重建的退稅單,從最近作廢的那張帶過到票日。
  - 差異容許值與延遲天數放在 `C_PM_TaxRefund_Param`,以今天生效的那筆為準;既有參數列可以改這兩欄。
  - 查詢頁第一、二層用上下兩個表格(月份 → 申報次)加年合計分組,不用 RowExpander;第一層的差異用已入帳單的 `DifferenceAmount` 合計;轉內銷與作廢的單不算進彙總。
  - `ExportDate` 在申報時取對到明細中最早的出口日期,撤回申報不清。
