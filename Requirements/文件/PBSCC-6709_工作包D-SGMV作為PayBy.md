# PBSCC-6709 工作包D:SGMV 作為 PayBy 就位

> 最後修訂:2026-12-07 08:05

- 負責人:Steve
- 交付階段:SGMV 作為付款公司(原 Phase 4)。T1、T3 已做完;T7 的腳本要補 5120 並重測;T2、T4、T5 照本版調整;T6 取消;T8 換成新的內容;T9 改成補寫已有的技術筆記
- 相依:無。不再依賴工作包 B
- 阻擋:工作包 C 的大胖子表要顯示 G、J、M 與 CLAIM 列,需要本包匯入的資料(經 AP API 取,分工總表 §2.8)
- 要改的 repo:`InvoiceImporter`(分支 `PBSCB-XXXX-D`)、`PBSC.C.AP`(分支 `PBSCC-6713`);`PBSC.C` 只讀。另在 `D:\Source Code\~SQL\~Table\` 新增建表腳本、在 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\` 新增資料腳本
- 行號基準:T1、T3、T7 是 2026-11-09 的 `main`(`InvoiceImporter` commit `636d576`、`PBSC.C.AP` commit `4eeacfe`);T2、T4、T5、T6、T8 提到「現在的寫法」時,指本包分支 2026-11-13 的版本(`InvoiceImporter` commit `4f326fd`、`PBSC.C.AP` commit `04c1b61`)。stored procedure 以 `D:\Source Code\~SQL\Procedure\` 的檔案為準。程式路徑以本包資料夾 `D:\WT\PBSCB-XXXX\D\` 為根,第一層是 repo 名稱
- 範圍:把 SGMV 付給出口公司的出口發票匯進 AP 成為 Payable,單價與金額照 PBSC 合同畫面的算法,並存下工廠別的合同金額;把出口公司開給 SGMV 的 CR-EXPORT／DR-EXPORT 也匯進 AP;建 SGMV 的基礎資料、科目與銀行帳戶;Trading 公司導入 SOP 草稿。先前做的收匯頁、工廠貨款資訊頁、三個 AP 實體、合同延伸表與 BOL 對照的呼叫要退掉
- 母方針:`D:\Claude Cowork\BQL\Payment Mgmt\docs\Phase4_SGMV作為PayBy就位_實作細節.md`(§四 改動設計、§五 驗收、§六 待決),以及 `D:\Claude Cowork\BQL\Payment Mgmt\docs\架構調整結論-PaymentMgmt.md` §2 的 D 與 §5.2;兩份說法不同時以後者為準。只供追溯,開工不必讀

## 1. 這包要做什麼

- 業務目的:出口公司(NBCP-E、DJCP-E、TJZYJ-E)開給 SGMV 的出口發票在 PBSC 都有,但現在進不了 AP,會計沒辦法在 AP 像處理其他應付帳款一樣審核、付款。把這些發票匯進 AP 之後,會計用 AP 現有的 Payable 與付款畫面就能做 SGMV 這一段的帳;大胖子表的合同金額、匯率與收匯日期也因此有系統來源,不用再人工維護 Excel。
- 這包負責:
  - 出口發票匯入:一支走重構後流程的 agent,把 SGMV 的出口發票建成「SGMV 付給出口公司」的 Payable。表頭金額是合同金額 RMB(G),每一列明細的單價與金額和 PBSC 的合同畫面相同;合同匯率(J)記在 Payable 上;另外存下依工廠拆開的合同金額(G、H)。
  - CR-EXPORT／DR-EXPORT 匯入:出口公司開給 SGMV 的扣款與加收(大胖子表的 CLAIM 列與 ADD 加收列),建成 SGMV 對出口公司的負數或正數 Payable。
  - SGMV 在 AEP 的基礎資料:付款方公司、對照、三家出口公司的收款方、付款條件,以及照會計科目表建的科目與付款銀行帳戶。
  - Trading 公司導入 SOP 草稿。
- 全部改完後:
  - 匯入程式每次執行,會把新的 SGMV 出口發票建成 Company = SGMV、Vendor = 出口公司、幣別 RMB 的 Draft Payable,金額是合同金額;CR-EXPORT／DR-EXPORT 也一樣建成 Draft Payable。AP 使用者審過後照既有流程付款。
  - AP 的付款畫面不變。大胖子表的 N(收匯手續費)由報表讀 PBSC 的參數(工作包 C 處理),AD(匯款手續費)這一期不取資料。
  - APMgmt 主畫面沒有新的頁籤。大胖子表(工作包 C,做在 PBSC)經 AP API 讀這些資料。

## 2. 先知道的事

先讀分工總表 §2.1(資料夾、分支、建置與資料庫規則)、§2.2(新表慣例)、§2.3(BOL 與 Payable 的關係用匯入歷史)、§2.7(AP 五層)、§2.8(報表各欄的來源)、§2.9(Importer 的限制與交易規則),以及 §4(分支與上線規則)、§5(共用檔案)。以下只寫這包才用到的。

### 2.1 這條交易在 AP 裡的樣子

- 出口發票是 PBSC `PO_INVOICE_HEADER.TYPE = 'EXPORT'` 的發票。開立者(`VENDOR_NO`)是出口公司,買方是 PO 的 Trading 公司(`PO_HEADER.TRADING_COMPANY`,本期是 SGMV)。〔查證:`CAP_GET_INVOICE_EXPORT_HEADER.sql` 第 26、31 行〕
- 在 AP 要建成「SGMV 付給出口公司」:
  - 付款方(PayBy):SGMV 的 `Core_Group`,用 `C_GroupMapping.MappingName = 'SGMV'` 找到。鍵值取 `PO_HEADER.TRADING_COMPANY`,跟海運匯入找 Trading 付款方的做法一樣(`OceanInvoiceAgent.Execute`,`OceanInvoiceAgent.cs:40-57`)。〔查證〕
  - 收款方(IssuedBy／PayTo):SGMV 群組底下、ID 等於出口公司代號的 `Core_Party`。同一個廠商編號在每個付款方公司底下各有一列 Party(`AEPContext.GetParty` 以 ID＋GroupUID 查,`AEPContext.cs:33-47`)。〔查證〕
  - 出口公司本身也是一個 `Core_Group`(工廠匯入的出口公司模式拿它當付款方)。它同時當 Group 又當 Party 不會互相干擾:`GetGroupMapping` 查 `C_GroupMapping`、`GetParty` 查 `Core_Party`,兩條路不交叉。〔查證〕
- 範例(示意值):
  - PBSC 出口發票:INV_NO = 600123、VENDOR_NO = NBCP-E、CUST_INV_NO = NB24-0012、INVOICE_DATE = 2024-01-02、所屬 BOL 的 CAP# = CA36-011、B/L Date = 2023-12-30、TRADING_COMPANY = SGMV、表頭 EXCHANGE_RATE = 7.10。
  - 建出的 AP Payable:PayBy = SGMV、IssuedBy = PayTo = SGMV 底下的 NBCP-E、ID = NB24-0012、ReferenceID = CA36-011、InvoiceDate = 2023-12-30(B/L Date)、Currency = RMB、Amount = 12,692.04、TargetCurrency = USD、TargetExchangeRate = 7.10、Status = Draft。出口發票自己的日期 2024-01-02 不存進 AP(§2.3)。

### 2.2 金額與幣別規則

出口發票上有兩種金額,不要混在一起:

- **發票明細金額**:`QUANTITY × UNIT_AMT`(RMB)。它等於工廠開給出口公司的金額〔查證:2026-11-12 正式站 5 個 CAP#,出口發票依工廠加總與工廠發票完全相同〕。
- **合同金額(G)**:SGMV 實際要付給出口公司的金額,也是 `Payable.Amount`。它是從工廠成本扣掉可退的稅、加上出口公司利潤換算出來的。退稅率 13%、利潤率 1% 時,約是發票明細金額的 89.38%〔查證:2026-11-12 正式站 34 列,32 列與大胖子表 G 欄差 0.01 以內〕。

單價與每一列金額的算法,以 PBSC 的合同畫面為準(`D:\Source Code\WEB\Ext2DevSite\Module\ExpDoc\ExpDoc4NBCP4RMB.aspx.vb` 第 893～908 行的 `COST`、`AMT`,合計在第 1518 行)〔查證〕。使用者會拿合同和 AP 的明細逐列對照,兩邊的單價、金額要相同。

不用 PBSC 的 stored procedure `CAP_GET_INVOICE_EXPORT_TOTAL_TOOL`(`D:\Source Code\~SQL\Procedure\WenData\CAP_GET_INVOICE_EXPORT_TOTAL_TOOL.sql`)的寫法:它以整張 BOL 為單位、每一列先把成本乘上數量再換算、還會加進 CR／DR-EXPORT 的金額(第 79～162 行)。公式和合同畫面相同,只差在進位的順序,所以少數發票的合計會和它差幾分。它也沒有單價;用金額除以數量反推出來的單價會和合同不一樣。

每一列依序判斷:

| 順序 | 條件 | 單價 | 這一列的金額 |
|---|---|---|---|
| 1 | 所屬 PO 是免費樣品,或品類是 `PDRF` | 發票的 `UNIT_AMT` | 不計(Free 列,見下面的說明) |
| 2 | 出口公司是 NBCP-E;或 `SystemParameter` 有一筆 `ParamTypeName = 'InvoiceParameter4B'`、`Name = 'NewRMBCalculation4' + 出口公司`、`DefaultValue = 出口公司`、`Active = 1`,且 B/L Date 落在它的 StartDate～EndDate | 成本 ÷ (1 + VAT) × (1 + VAT − 退稅率) × (1 + 利潤率);每乘除一步先進位到小數 8 位 | 數量 × 單價,進位到小數 2 位 |
| 3 | 出口公司是 DJCP-E,且不符合第 2 列(舊算法) | 用市場匯率換算的舊公式。本包不實作,遇到時的處理見 T4 | |
| 4 | 其他 | 發票的 `UNIT_AMT` | 數量 × 單價,進位到小數 2 位 |

各列金額加總就是整張發票的 G,也是 `Payable.Amount`;依工廠加總就是工廠別的 G。

Free 列(第 1 列)沿用 AP 既有的做法:

- 明細照存發票的數量與單價,類型記 Free(`C_AP_Payable_Item.Type = 1`)。AP 畫面上這一筆的金額顯示 0,不算進表頭金額、Balance Remaining 與核准分錄〔查證:`PBSC.C.AP\AEP.PBSC.C.AP.DAL\Payable\PayableItemRepository.cs` 第 39 行、`PBSC.C.AP\APWebSite\Module\AccountsPayable\PayableView.aspx` 第 1806 行、`PBSC.C.AP\AEP.PBSC.C.AP.BLL\Journal\JournalManager.cs` 第 87 行〕。Trading 發票的匯入就是這樣存(`InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Model\InvoiceAgent\TradingInvoiceAgent.cs` 第 215～227 行)〔查證〕。
- 合同畫面把這種列的金額記成 `UNIT_AMT`(不乘數量)並算進 Total。所以發票有 Free 列時,`Payable.Amount` 會比合同畫面的 Total 少掉這些列的金額,這是預期中的差異。
- Free 列不算進工廠別金額;只有 Free 列的工廠,不寫工廠別金額。

樣品單(`PO_HEADER.ORDER_TYPE = 'SMP'`)的出口發票照常建 Payable,不依訂單類型過濾,和工廠發票的匯入一致〔查證:設定鍵 `China.ExportCompany.FactoryInvoice.Export.OrderType` 的值含 `SMP`;`FactoryInvoiceAgent.cs` 第 289 行以 `QUANTITY × UNIT_AMT` 算金額,不看 PBSC 明細的 `TOTAL_AMT`〕。這種發票在 PBSC 的明細 `TOTAL_AMT` 可能都是 0、合同畫面會出現「Free of Charge」字樣,不影響匯入。

第 2 列公式的各個輸入(合同畫面的取法在同一個檔第 786～882 行,和下表相同〔查證〕;括號裡是 SP 的行號):

| 輸入 | 來源 | 依哪個日期 |
|---|---|---|
| 成本 | 工廠成本 `PO_DETAIL.VENDOR_COST`(每單位)。BOL 的 `SHIP_TO_STATE` 是 HK、TJ、SH、NB、TW 時改用明細的 `UNIT_AMT`(第 66～67、169 行;合同畫面是 `CheckDeemAsHKLC`) | |
| 工廠成本的取法 | 發票明細 `PARENT_LINE_ID` → `PO_CONTAINER_DETAIL.LINE_ID`,再由 `PO_CONTAINER_DETAIL.PARENT_LINE_ID` 直接接 `PO_DETAIL`;接不到時經 `PO_FACT_PO_DETAIL` 再接 `PO_DETAIL`(第 180～201 行) | |
| VAT | `SystemParameter`:`ParamTypeName = 'TaxRabateParameter'`、`Name LIKE 'Default4VAT%'`,值 ÷ 100(函式 `fn_getSysParamDecimalValueByDateRange`) | BOL 的 `OrgBolDate`(年份大於 1900 時),否則 B/L Date |
| 退稅率 | 先找品項的 `TaxRate`(`ProdID` = 品號、`Country = 'CHN'`、`RateType = 0`);沒有再找品類的 `TaxRate`(`ProdClass` = 品類、`ProdID` 空白);都沒有用預設值 `SystemParameter` 的 `Default4ERAD` ÷ 100(第 210～222 行) | `TaxRate` 依 B/L Date;預設值取的是執行當天的值 |
| 利潤率 | `PO_VENDOR_RATES`:`STATUS = 1`、`TYPE = 'Export Company Profit'`、`VENDOR_NO` = 出口公司的 `RATE`;沒有就是 0(第 51～55 行;合同畫面是 `GetCurrentRate`) | B/L Date |

VAT、預設退稅率、利潤率都是小數 2 位的變數,要照做才會跟合同畫面對得上。

其他欄位:

- H(合同金額 USD):非 Free 列的 `QUANTITY × UNIT_AMT ÷ 明細匯率` 進位到 2 位後加總,只存在工廠別金額。報表這一期不讀 H(分工總表 §2.8),先維持這個寫法(§2.5)。
- J(合同匯率)＝ 表頭 `EXCHANGE_RATE`,記在 `Payable.TargetExchangeRate`。
  - 還沒定案:J 要用出口發票的匯率還是 B/L 週匯率,待確認 CheckList 第 63 項的狀態是「待回覆」(2026-11-19 已在 PBSCC-6713 留言請 QA 問使用者)。這一期先照出口發票匯率交付(Steve 2026-12-07 定)。〔查證:CheckList 第 63 項〕正式站一月資料 71 個 CAP# 有 29 個會和 Excel 差 0.01;QA 測到這種 0.01 的差異先不當成錯。使用者回覆是 B/L 週匯率的話,要改 `ExportInvoiceAgent_Asia`、`ExportClaimInvoiceAgent_Asia` 寫 `TargetExchangeRate` 的來源,已匯入的 Payable 要重算,§5 給工作包 C 的說明與 T7 第 1、2 步跟著改。
- 幣別:Payable.Currency 是 AP 認得的 `RMB`(AP 畫面的幣別選項寫死 USD／RMB／CAD,例如 `PayableMgmt.aspx:324`)〔查證〕;TargetCurrency = `USD`。

範例(示意值;NBCP-E、VAT 13%、退稅率 13%、利潤率 1%):

| 明細 | 工廠 | 數量 | 成本 | 單價 | 這一列的金額 |
|---|---|---|---|---|---|
| 1 | JSCB | 100 | 71.00 | 71.00 ÷ 1.13 × 1.00 × 1.01 = 63.46017699 | 100 × 63.46017699 = 6,346.02 |
| 2 | JSND | 50 | 142.00 | 126.92035398 | 6,346.02 |
| 3(免費樣品) | JSND | 10 | | 71.00(發票單價) | 不計 |
| 合計 | | | | | 12,692.04 |

工廠別的 G:JSCB 6,346.02、JSND 6,346.02。

實際資料〔查證:2026-11-17〕:正式站 CAP# GA38-074 的出口發票(DJCP-E,18 列)照這個算法,每一列的單價、金額與合計 378,928.95 都和合同畫面相同;DEV 的 CAP# STX25-0320(DJCP-E,樣品單,一列 Free、一列一般)一般列的單價、金額也相同,合同畫面 Total 1,168,208.42,`Payable.Amount` 是 1,168,208.41(少 Free 列的 0.01)。

### 2.3 新表與大胖子表欄位

- `C_PM_ExportInvoiceFactory`:一張出口發票 Payable 的每家工廠一列,`ContractAmountLocal`、`ContractAmountUSD` 是那家工廠的 G、H;`LocalCurrency` 是 `ContractAmountLocal` 的幣別,寫入 `Payable.Currency`(目前都是 RMB,欄名不限定 RMB,日後其他幣別的出口公司也能用)。匯入時寫入,不提供修改。大胖子表一列是一家工廠,G 也是一列一工廠;AP 的 Payable 明細上工廠只寫在可以被使用者改的備註文字裡,所以匯入時要另外存下來。CR-EXPORT／DR-EXPORT 匯入的 Payable 也在這張表寫一列(T8)。
- 整張發票的 G、J 不另外存:G 就是 `C_AP_Payable.Amount`,J 就是 `C_AP_Payable.TargetExchangeRate`。
- 報表怎麼找到這些資料:大胖子表在 PBSC 查出 BOL 與底下的發票號,把發票號傳給 AP API;API 用匯入歷史找到 Payable(分工總表 §2.3),再讀 Payable、這張表與付款。API 由工作包 C 做,本包只保證資料存在(§5)。
- 先前另外做了三張表,已取消:
  - `C_PM_ExportInvoiceExt`(一張出口發票一列的合同延伸欄位):G、J 和 Payable 上的值重複;AG(出口發票開具時間)報表不實作;H、I、K、L 這一期不取資料。AG、H 日後要用時,PBSC 的出口發票上就有;I、K、L 沒有系統來源,要用時再決定存在哪裡。
  - `C_PM_FXReceipt`(收匯)與 `C_PM_PayableExt`(AB、AD):收匯日期就是 SGMV 那筆付款的付款日、收匯手續費由報表讀 PBSC 的參數(不存在 AP)、收匯金額由報表算;AB 改用 AP 的到期日;AD 這一期不取資料(T5 背景)。

### 2.4 Importer 的限制:只換 Lib、交易內只碰 AEP 庫

規則在分工總表 §2.9。本包的對應做法:

- 正式站部署 Importer 只換 `PBSC.C.AP.InvoiceImporter.Lib.dll`。部署資料夾 `D:\Source Code\Deployment_Folder\YAEP\PBSC.C.AP.InvoiceImporter\` 裡的 `AEP.PBSC.C.AP.*.dll` 是 2022-03-02 的檔,`AEP.Data.ORM.Dapper.dll` 是 2021-08-06 的檔,後者與 Lib 編譯用的 `InvoiceImporter\ExternalDll\AP\AEP.Data.ORM.Dapper.dll` md5 不同。〔查證:2026-11-09 比對檔案日期與 md5〕
- 所以 Importer 這側:
  - 不呼叫 AP 五層這次新增或修改的成員。正式站的舊 DLL 沒有這些,執行時會失敗。〔推導〕 只用各 agent 現在就在用的 `PayableManager`、`PayableItemManager`、`PayableImportHistoryManager` 等。
  - 寫 `C_PM_ExportInvoiceFactory` 用 Lib 自己的資料存取類別 `PMExportInvoiceExtContext`(繼承 `AEPDbBase`)。
  - ORM 只用 Lib 已在正式站跑過的 `Query`、`Query<T>`、`Execute`、`QueryFirst<T>`,不用 `ExecuteScalar`。部署版 ORM 的 `DbEntities.Execute` 回傳 `int`。〔查證:以反射讀與部署版 md5 相同的 `InvoiceImporter\ExternalDll\AEP.Data.ORM.Dapper.dll`;`Execute` 已在 `PBSCContext.cs:559` 使用〕
- 建 Payable 的 `TransactionScope` 內只寫 AEP 庫;PBSC 的資料(含算 G 要用的全部輸入)都在交易開始前讀好;交易內不呼叫 `this.Log`。失敗訊息先存在變數,離開 `using` 之後再記。

### 2.5 先照預設做、回覆後要改的事項

- H(合同金額 USD)要不要換算成合同金額的美金:預設維持現在的寫法(發票明細金額 ÷ 明細匯率)。報表這一期不讀 H;Steve 定案後只改 T4 新查詢的那一欄。
- 對不到 PBSC `PRODUCT` 的發票明細列:合同畫面不會顯示,本包也不建成明細、不計金額。T4 第 9 步之 5 把有這種列的發票列在回報裡。
- AP 的 SGMV 傳票不匯出到會計系統(Steve 2026-11-16,待確認 CheckList 第 4 項):SGMV 的進貨與應付傳票照現行由 PBSC 每週產生文中的匯入檔(`D:\Source Code\~SQL\Procedure\WenData\CAP_GET_WEN_DATA_BY_TRADING_002_COST.sql`),AP 對 SGMV 只用來管付款。所以 AP 裡 SGMV 的傳票只是 AP 內部的紀錄:金額是人民幣、匯率記 J,和文中的美金金額(匯率取該 BOL 內陸運費發票的匯率)對不起來,這是預期中的差異。科目仍照文中的做法設,方便對照。
- 預付科目(預設科目類型 230):SGMV 不設。只影響 IssuedBy 與 PayTo 不同的 Payable(核准分錄少寫兩列 Prepaid,不擋)與預付款功能(會擋下並提示)。SGMV 日後要用預付款時,先請會計指定科目,在 T7 的腳本加一筆 Type 230 預設。

## 3. 開工前提

- 照分工總表 §2.1 建好 `D:\WT\PBSCB-XXXX\D\`:`InvoiceImporter` 在分支 `PBSCB-XXXX-D`、`PBSC.C.AP` 在分支 `PBSCC-6713`,`PBSC.C` 只讀,目錄連結含 `InvoiceImporter\packages`。
- 能用 SSMS 連 DEV 的 AEP 庫與 capbarbell 庫,AEP 庫有建表與改表權限;沒有就請 Steve 代建或代執行(分工總表 §2.1)。DEV 這兩個庫在同一台,可以用 `capbarbell.dbo.<表>`、`AEP.dbo.<表>` 跨庫查詢。
- 執行 `ManualVersion` 前,確認 `InvoiceImporter\PBSC.C.AP.InvoiceImport.ManualVersion\App.config` 生效中的連線字串是 Developing 那一組。
- DEV 是各包共用:本包在 DEV 造的測試資料測完要刪掉。動 DEV 的 AP 站台之前,先經 Steve 跟 Will 確認(分工總表 §2.1);刪本包 T2 的三張 `C_PM_` 表不用問 Will。
- 工作包 A 會在 `C_AP_Payable` 加一欄;合併 `PBSC.C.AP` 的整合分支 `feature/PBSCC-6709` 時若已含 A,DEV 要先有這一欄(分工總表 §4)。本包的 `PBSC.C.AP` 分支已經合進過 A 的程式。
- 本包分支上已經做過的事〔查證:2026-11-13 `git log`〕。T1、T3 做完了不用動;T7 的科目腳本要補 5120 後在 DEV 重跑,並用新算法重測(T7)。下面幾個 commit 的內容要照本版調整或退掉,各 Todo 會寫怎麼做:

| repo | commit | 內容 | 本版怎麼處理 |
|---|---|---|---|
| `InvoiceImporter` | `9030267` | T3 設定鍵與查詢 | 不動 |
| `InvoiceImporter` | `78d7078`、`d82ec6e` | T4 出口發票 agent | 單價與金額的算法要改、合同延伸列的寫入要拿掉(T4) |
| `InvoiceImporter` | `ee4a624` | 原 T8:呼叫 `WriteBOLMapping` | 退掉(T4);revert 會在註解處衝突,見 T4 第 4 步之 13 |
| `InvoiceImporter` | `dae6146`、`324d93a` | 程式註解的暫用票號改成 PBSCC-6713 | 不動;`dae6146` 改過 `ee4a624` 那段的註解,所以 revert `ee4a624` 會衝突 |
| `InvoiceImporter` | 4 個合併 commit(`a4adf5f`、`86ce60f`、`ab88917`、`4f326fd`) | 把整合分支(含工作包 B 的 BOL 對照)合進來 | 工作包 B 的 T8 在整合分支退掉後,再合一次整合分支 |
| `PBSC.C.AP` | `37a3b39` | 原 T5:三個 AP 實體 | 退掉(T5) |
| `PBSC.C.AP` | `f6eebe4` | 原 T6:收匯頁與工廠貨款資訊頁 | 退掉(T5) |
| `PBSC.C.AP` | `0471569` | 程式註解的暫用票號改成 PBSCC-6713,改到上面兩個 commit 的 29 個檔 | 先退這個,再退上面兩個(T5) |
| `PBSC.C.AP` | `release/PBSCC-6713` 分支 | 只含原 T5、T6 | 作廢,刪掉這個本機分支(沒有推上去);T5 退完後本包在 `PBSC.C.AP` 沒有淨改動,不用再開(§5) |
| DEV 的 AEP 庫 | | 四張表 `C_PM_ExportInvoiceExt`、`C_PM_ExportInvoiceFactory`、`C_PM_FXReceipt`、`C_PM_PayableExt` | 只留 `C_PM_ExportInvoiceFactory`,其他三張刪掉(T2) |

## 4. Todo

### T1 SGMV 基礎資料:查 DEV 現況,建付款方公司、對照、出口公司收款方與付款條件

**要做什麼**

在 DEV 的 AEP 庫建好 SGMV 當付款方要用的資料(不含科目與銀行帳戶,那是 T7),讓 T4 的匯入找得到付款方、收款方與付款條件。後面幾個 Todo 要用的 PBSC 端資料也在這裡一次查清楚。

**改完使用者看到什麼**

重載快取後,AP 各畫面的 Company 下拉多一個 SGMV。付款畫面選 SGMV 時,Vendor 選得到三家出口公司〔查證:2026-11-10 DEV 畫面實測〕;Checking Account 在 T7 之前是空的。其他公司的資料不變。

**資料範例**(示意值)

- `Core_Group`:ID = SGMV、Name = PBSC `VENDOR` 裡 SGMV 的公司名、Type = 300、Status = 1。
- `C_GroupMapping`:GroupUID = 上一列 UID、MappingName = SGMV、MappingID = 空字串。
- `Core_Party` ×3:GroupUID = SGMV 的 UID、ID = NBCP-E／DJCP-E／TJZYJ-E,名稱與地址取 PBSC `VENDOR`。
- `Core_Party_Type_Relation` ×3:每個 Party 掛 `Core_Party_Type.ID = 'EXPORT'`。
- `C_PaymentTerm`:SGMV 群組底下 Type = 1 的付款條件,ID 例如 `B/L + 0`。

**要改的地方**

1. 寫只讀的檢查腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\已完成\檢查_SGMV導入前現況_DEV.sql`,分兩段,段首註明在哪個庫執行:
   - A 段(DEV,AEP 庫):
     - A1:`Core_Group` 有沒有 SGMV(ID、Name、Abbrev 任一含 SGMV)。
     - A2:`C_GroupMapping` 接 `Core_Group`,列出 MappingName 或 MappingID 為 SGMV、HKKW、HKTYH、HKLC-US、NBCP-E、DJCP-E、TJZYJ-E 的列,帶出 MappingID、SBTID、SBTName 與群組的 Type、Status、ParentUID、Sort。
     - A3:`Core_Party_Type` 中 ID 為 EXPORT、TRADING、FACTORY 的列。
     - A4:ID 為 HKKW、HKTYH 的 `Core_Party` 各掛了哪些 `Core_Party_Type`(經 `Core_Party_Type_Relation`),當 Party 掛型別的範本。
     - A5:MappingName = NBCP-E 的群組底下,`C_PaymentTerm` 中 Type = 1、Status = 1 的 ID、DueDays、DiscountDays、DiscountRate。
     - A6:HKKW 群組在 `C_ChartOfAccount_Default` 設了哪些 Type(T7 要照這份清單問會計)。
   - B 段(DEV,capbarbell 庫),共同條件:`PO_INVOICE_HEADER.TYPE = 'EXPORT'`、`STATUS = 'Closed'`、`PO_HEADER.TRADING_COMPANY = 'SGMV'`(經 `PO_BOL.BOOKING_NO = PO_HEADER.PO_NO`)、`PO_BOL.BILL_OF_LADING_DATE >= '2023-12-01'`:
     - B1:依 `FOREIGN_CURRENCY`(NULL 另列)、`PO_BOL.EBWF_STAGE`、`VENDOR_NO` 分組的張數;另算 `Ref_Exchange_Rate` 不是 NULL 也不是 1 的張數、`CUST_INV_NO` 空白的張數、`PO_BOL.EXPORT_REFERENCE LIKE '%S'` 的張數。
     - B2:同一 `VENDOR_NO` 下 `CUST_INV_NO`＋`EXPORT_REFERENCE` 重複的組合(重複的話,AP 的判重會把第二張當成已存在)。
     - B3:NBCP-E、DJCP-E、TJZYJ-E 的 `VENDOR.VENDOR_CURRENCY`,以及有效的 `PO_VENDOR_RATES`(TYPE = 'PAYMENT TERM'、STATUS = 1)接 `LOOKUP`(TYPE = 'PaymentTerm4B'、ACTIVE = 1)得到的付款條件字串;寫法照 `CAP_GET_INVOICE_EXPORT_HEADER.sql` 第 50-59 行。
     - B4:`VENDOR` 中 SGMV 與三家出口公司的 VENDOR_COMPANY_NAME、VENDOR_ADDRESS、VENDOR_CITY、VENDOR_STATE、VENDOR_ZIP、VENDOR_COUNTRY、VENDOR_PHONE、VENDOR_FAX。
     - B5:同一張 BOL 有幾張 SGMV 出口發票(依 BOL_NO 分組,列出超過一張的);大胖子表以 BOL 彙總出口發票,要知道這種情況多不多。

   執行結果附在交回時的回報裡。
2. 依 A 段結果決定怎麼建:
   - A1 已有 SGMV 群組:沿用它的 UID,不新建;它的 Type 不是 300 或 Status 不是 1 → 停下回報 Steve(改既有列可能影響已在用的地方)。
   - A2 已有 SGMV 對照:沿用;沒有就新建。
   - A3 沒有 EXPORT 型別:停下回報 Steve,不要自己新增 Party 型別。
   - MappingID 填空字串。這張表的 MappingID、SBTID、SBTName 都是 NOT NULL,寫不進 NULL〔查證:DEV 欄位定義〕;不要為了存 NULL 去改欄位定義。Importer 以 `string.IsNullOrEmpty(MappingID)` 判斷(`AEPContext.cs` 第 89 行),空字串與 NULL 行為相同。不填數字 Loc 的理由:Importer 裡 `MappingID` 只用在「找不到 Party 時自動建立」那條路(`AEPContext.GetParty`,`AEPContext.cs:89-124`;會呼叫 `CheckVendorLinkedAndCreate` 寫 PBSC、而且要求 MappingID 是數字),本包事前建好 Party,不走那條路。〔查證:Lib 內搜尋 `MappingID`,只出現在 `AEPContext.cs` 第 89、91、111、114 行〕 A2 若顯示 HKKW 等既有列的 MappingID 是數字 Loc,把值附在回報裡,SGMV 仍填空字串。
   - 查群組的條件是 `MappingID = @Mapping OR MappingName = @Mapping`(`GroupMappingRepository.GetGroupMapping`),拿空字串去查會對到這一列。本包新寫、以公司代碼查群組的程式,查之前先擋空字串。
   - SBTID、SBTName:A2 中 HKKW 那一列是空的就填空字串;有值就停下問 Steve 要填什麼。
3. 寫建立腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\建立_SGMV基礎資料_AEP.sql`(DEV,AEP 庫)。每段先 `IF NOT EXISTS` 再寫入,可以重跑;全部包在一個交易,最後 SELECT 出寫入的列:
   - `Core_Group`:Type、ParentUID、Status 照 A2 中 HKKW 的群組;ID 與 Abbrev = `SGMV`;Name 用 B4 的 SGMV 公司名;Sort 接在既有最大值之後。
   - `C_GroupMapping`:GroupUID、MappingName = `SGMV`、MappingID、SBTID、SBTName = 空字串(理由見第 2 步)。
   - `Core_Party` ×3:欄位對應照 `AEPContext.GetParty` 的建立寫法(`AEPContext.cs:59-75`:Name ← VENDOR_COMPANY_NAME,Country／State／City／Zip／Address／Phone／Fax ← 同名 VENDOR 欄位,Status = 1)。值用 B4 的結果寫成常值:正式站的兩個庫是否同台未查,常值腳本兩邊都能跑。
   - `Core_Party_Type_Relation` ×3:TypeUID = A3 的 EXPORT、Status = 1。A4 顯示既有 Trading Party 還另掛了其他型別時,回報 Steve 再決定要不要一起掛。
   - `C_PaymentTerm`:B3 查到的付款條件字串(出口公司沒有有效設定時 SP 會回 `B/L + 0`),在 A5 找同 ID 的列,複製一份到 SGMV 群組(新 UID、GroupUID 換成 SGMV,其餘照抄)。A5 找不到同 ID 的列:不要自己編天數,回報 Steve;匯入照樣能跑,只是到期日會等於 Invoice Date(T4「要改的地方」第 4 步之 6)。
4. 在 DEV 執行建立腳本,然後重載 DEV AP 站台的快取:依序開 `cacheReload.ashx?k=Group`、`?k=Vendor`、`?k=PaymentTerm`(`CacheReloadHandler` 以參數 `k` 指定 `DrKnowAllKeys`,`APWebSite\App_Code\Handlers\CacheReloadHandler.cs`)〔查證〕,或重啟站台。

**不要做的事**

- 不要建科目、科目對照、銀行帳戶:在 T7 建。
- 不要建 XMZT-E 的 Party:該案已暫停(母方針 §六 #14)。
- 不要改 HKKW 等既有公司的任何列。

**怎麼測**

1. 建立腳本再執行一次 → 沒有新增任何列。
2. DEV,AEP 庫 → 第一段一列,群組 Type = 300、Status = 1;第二段三列,各掛 EXPORT:
   ```sql
   -- 條件與 GroupMappingRepository.GetGroupMapping 相同(PBSC.C\AEP.PBSC.C.DAL\GroupMappingRepository.cs:20)
   SELECT M.MappingName, M.MappingID, G.UID, G.ID, G.Type, G.Status
   FROM   C_GroupMapping M INNER JOIN Core_Group G ON G.UID = M.GroupUID
   WHERE  M.MappingID = 'SGMV' OR M.MappingName = 'SGMV';

   SELECT P.ID, P.Name, T.ID AS PartyType
   FROM   Core_Party P
          INNER JOIN Core_Group G ON G.UID = P.GroupUID AND G.ID = 'SGMV'
          LEFT  JOIN Core_Party_Type_Relation R ON R.PartyUID = P.UID
          LEFT  JOIN Core_Party_Type T ON T.UID = R.TypeUID
   ORDER BY P.ID;
   ```
3. 開 DEV 的 AP 站台 → 「AP Invoice (Add/Edit)」「Payable (Approve/Print)」兩個頁籤的 Company 下拉都有 SGMV。付款畫面選 SGMV 時 Vendor 選不到出口公司 → 回報 Steve,附 A4 結果。
4. 其他公司在下拉裡的內容與執行前相同。

**背景**

母方針 §4.1.5、§4.1.6、§4.2。`C_GroupMapping` 沒有維護畫面,只能直接寫資料表。Company 下拉來自 `DrKnowAll.GetCorporate()`(條件 Type = Corporate 且 Status = 1,`APWebSite\App_Code\Cache\DrKnowAll.C.cs:64`);Vendor 清單來自 `DrKnowAll.GetVendor()`,依 Party 型別的類別撈(`DrKnowAll.B.cs:55-69`)〔查證〕,所以 Party 要掛型別才會出現;只掛 EXPORT 型別就夠,DEV 畫面實測選得到〔查證〕。這幾個 DrKnowAll 檔名在 `.C`、`.B` 前面夾了一個零寬字元,用萬用字元或搜尋方法名找檔比較快。

### T2 工廠別金額表;刪掉 DEV 上用不到的三張

**要做什麼**

`C_PM_ExportInvoiceFactory` 留著(欄位意義見 §2.3)。先前一起建的 `C_PM_ExportInvoiceExt`、`C_PM_FXReceipt`、`C_PM_PayableExt` 已取消,把 DEV 上的表與建表腳本刪掉。

**改完使用者看到什麼**

操作與畫面不變。

**要改的地方**

1. 建表腳本是 `D:\Source Code\~SQL\~Table\TABLE C_PM_ExportInvoiceFactory.sql`,已經寫好,不用改。檔頭照 `D:\Source Code\~SQL\Table Temple.sql`(Author、Purpose、Refernce 寫 `PBSCC-6713`、Created Date);純 ASCII、CRLF,註解寫英文。
2. `TABLE C_PM_ExportInvoiceFactory.sql`:
   ```sql
   -- TABLE C_PM_ExportInvoiceFactory
   -- DROP TABLE C_PM_ExportInvoiceFactory
   -- SELECT * FROM C_PM_ExportInvoiceFactory
   CREATE TABLE [C_PM_ExportInvoiceFactory] (
   	[UID] [uniqueidentifier] NOT NULL,
   	[PayableUID] [uniqueidentifier] NOT NULL,
   	[FactoryNo] [nvarchar](50) NOT NULL,
   	[LocalCurrency] [varchar](10) NOT NULL,
   	[ContractAmountLocal] [decimal](18, 2) NOT NULL,
   	[ContractAmountUSD] [decimal](18, 2) NOT NULL,
   	[CreatedOn] [datetime] NOT NULL,
   	[CreatedBy] [nvarchar](50) NOT NULL,
   	[ModifiedOn] [datetime] NOT NULL,
   	[ModifiedBy] [nvarchar](50) NOT NULL,
   	CONSTRAINT [PK_C_PM_ExportInvoiceFactory] PRIMARY KEY CLUSTERED ([UID]) ON [PRIMARY]
   ) ON [PRIMARY]
   GO
   CREATE UNIQUE NONCLUSTERED INDEX [IX_U_C_PM_ExportInvoiceFactory_PayableUID_FactoryNo] ON [C_PM_ExportInvoiceFactory] ([PayableUID], [FactoryNo]) ON [PRIMARY]
   GO
   ```
3. 表建在 AEP 庫,因為要跟 `C_AP_Payable` 同庫查詢,Importer 的 `AEPDbBase` 也連這個庫(`AEPDbBase.cs:7`)。〔查證〕 DEV 已經建好。
4. 刪掉用不到的三張。要等兩件事做完才刪,否則會出錯:T5 退掉 AP 的三個實體與兩個頁面(DEV 的 AP 站台才不會再讀這些表)、T4 拿掉合同延伸列的寫入(匯入才不會再寫 `C_PM_ExportInvoiceExt`)。
   - 寫 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\刪除_用不到的C_PM表_DEV_AEP.sql`:開頭 `USE AEP;`,先 SELECT 三張表的筆數留底,再 `DROP TABLE C_PM_ExportInvoiceExt`、`DROP TABLE C_PM_FXReceipt`、`DROP TABLE C_PM_PayableExt`。只在 DEV 執行;正式站沒有這三張表。同一個資料夾建空的 `刪除_用不到的C_PM表_DEV_AEP_結果.txt`。
   - 刪掉 `D:\Source Code\~SQL\~Table\` 的 `TABLE C_PM_ExportInvoiceExt.sql`、`TABLE C_PM_FXReceipt.sql`、`TABLE C_PM_PayableExt.sql`(這個資料夾沒有 git)。
5. DEV 上先前用舊算法匯入、已付款的 4 張 SGMV Payable(1287280 TD36-216、1232639 CA36-100、1317106 CA37-094_DR1SA、1320099 TD37-097)在 T4 改完後清掉重匯:作廢這 4 筆付款,刪 Payable、明細、工廠別金額與匯入歷史,再用新算法單張重匯。腳本放 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\`,先 SELECT 留底,附空結果檔。理由:C 驗收用這幾個 CAP# 對 G 時要是新算法的值,T7 也才能用它們測新算法。

**不要做的事**

- 不要加實體 FK(分工總表 §2.2)。
- 不要用 `PayableUID` 當主鍵:一張 Payable 有多家工廠,用 (`PayableUID`, `FactoryNo`) 唯一索引保證不重複。
- 不要在 `C_PM_ExportInvoiceFactory` 加整張發票層級的欄位(合同匯率、出口發票日期等):那些值在 Payable 或 PBSC 上已經有(§2.3)。

**怎麼測**

1. DEV,AEP 庫 → 看到兩筆:一個主鍵、一個唯一索引:
   ```sql
   USE AEP;
   SELECT t.name AS TableName, i.name AS IndexName, i.is_unique, i.is_primary_key
   FROM   sys.indexes AS i INNER JOIN sys.tables AS t ON t.object_id = i.object_id
   WHERE  t.name = 'C_PM_ExportInvoiceFactory' AND i.name IS NOT NULL;
   ```
2. 第 4 步做完後 `SELECT name FROM sys.tables WHERE name IN ('C_PM_ExportInvoiceExt', 'C_PM_FXReceipt', 'C_PM_PayableExt')` → 0 列。

**背景**

母方針 §4.3.1。`C_PM_ExportInvoiceFactory` 是為了報表的工廠別 G、H 加的,母方針沒有。正式站要先建這張表再換程式(分工總表 §4):表不在時,T4 寫工廠別金額會失敗,整張發票回復、不會建 Payable。母方針的合同延伸表 `C_PM_ExportInvoiceExt` 不建,理由見 §2.3。

### T3 Importer:新增兩個設定鍵與出口發票專屬查詢

**要做什麼**

讓 Importer 能列出要匯入的出口發票:新增設定鍵 `Export.Import.StartDate`、`Export.TradingCompany`,寫專屬查詢 `Get_Export_Invoice()`,出口發票明細類別補 Free 標記欄位。

**改完使用者看到什麼**

操作與畫面不變;T4 的 agent 才會用到。

**資料範例**(console `App.config` 新增的三行,DEV 值)

```xml
<!-- PBSCC-6713:出口發票匯入,付款方為 Export.TradingCompany 列出的 Trading 公司 -->
<add key="Export.Import.StartDate" value="2023/12/01"/>
<add key="Export.TradingCompany" value="SGMV"/>
```

**要改的地方**

1. `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Config.cs`:在 `Trading_Import_StartDate`(:306-321)之後新增兩個屬性,前面加 `PBSCC-6713` 註解:
   - `Export_Import_StartDate`:讀 `Export.Import.StartDate`,解析與回傳格式照 `Trading_Import_StartDate`(:310-319,解析失敗回空字串)。
   - `Export_TradingCompany`:讀 `Export.TradingCompany`,以逗號切成 `List<string>`,寫法照 `Trading_InvoiceType`(:288-295)。值是 `PO_HEADER.TRADING_COMPANY` 的代碼;寫成設定,是為了下一家 Trading 公司導入時不改程式。
2. 三個 `App.config` 在 `Trading.Import.StartDate` 那一行之後加「資料範例」的三行:
   - `InvoiceImporter\PBSC.C.AP.InvoiceImporter\App.config`(:82 之後)
   - `InvoiceImporter\PBSC.C.AP.InvoiceImport.ManualVersion\App.config`(:99 之後)
   - `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib.Tests\App.config`(:88 之後)

   `2023/12/01` 是 DEV 值,讓 T7 能匯入 2024 年 1～7 月做比對(大胖子表 JAN 分頁含 2023-12-30 的 B/L)。正式站的值不要寫進這裡:正式站設在本包上線當週的 B/L Date,只匯新的出口發票(§5)。
3. `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Data\PBSCContext.cs`:在 `GetTradingCompanyList()`(:1113-1123)之後新增 `public List<POInvoiceInfoEntity> Get_Export_Invoice()`,結構照 `Get_Trading_Invoice()`(:1066-1107):
   ```sql
   SELECT PO_INVOICE_HEADER.INV_NO, PO_INVOICE_HEADER.BOL_NO, PO_INVOICE_HEADER.[TYPE], PO_INVOICE_HEADER.VENDOR_NO,
          PO_BOL.EXPORT_REFERENCE, PO_BOL.BILL_OF_LADING_DATE, PO_BOL.SHIP_TO_STATE, PO_HEADER.TRADING_COMPANY
   FROM   PO_INVOICE_HEADER
          INNER JOIN PO_BOL    ON PO_BOL.BOL_NO = PO_INVOICE_HEADER.BOL_NO
          INNER JOIN PO_HEADER ON PO_HEADER.PO_NO = PO_BOL.BOOKING_NO
   WHERE  PO_INVOICE_HEADER.[TYPE] = 'EXPORT'
     AND  PO_INVOICE_HEADER.[STATUS] = 'Closed'
     AND  PO_HEADER.TRADING_COMPANY IN @TradingCompanyList
     AND  PO_BOL.EBWF_STAGE IN @BOLStageList
     AND  PO_BOL.BILL_OF_LADING_DATE >= @StartBOLDate
     AND  DATEDIFF(MONTH, ISNULL(PO_INVOICE_HEADER.UPDATE_DATE, PO_BOL.BILL_OF_LADING_DATE), GETDATE()) <= @MaxMonthPeriod
   ```
   - 只取這幾欄就夠:agent 逐張處理時會再用 `GetInvoiceInfo(INV_NO)`(:290-329)讀完整表頭,清單只用來分組與篩選;Trading 也是這樣(`TradingInvoiceAgent_NorthAmerica.cs:49`)。〔查證〕
   - `@TradingCompanyList`:`Config.Export_TradingCompany`,參數寫法照 :1093 的 `DbString`。清單是空的,或 `Config.Export_Import_StartDate` 是空字串,直接回傳空清單、不查資料庫,避免設定漏填時把所有歷史出口發票一次匯進來。
   - `@BOLStageList`:新增 `private readonly List<string> _LIST_VALID_BOL_STAGE_FOR_EXPORT = new List<string>() { "Importing", "Receiving", "AP Review", "Complete" };`,放在 `_LIST_VALID_BOL_STAGE_FOR_TRADING`(:1339)之後,和 Trading 分開宣告。四種階段同 PBSC `InvoicingService.getInvoiceInfoByCAPNo`;發票狀態仍是 `Closed`。
   - `@MaxMonthPeriod`:`GetMaxMonthPeriod(Config.ChinaExportCompanyPeriodMaxMonth)`(:1205;設定鍵 `China.ExportCompany.Period.MaxMonth`,console 目前是 30)。理由:出口發票跟工廠匯入的出口公司模式是同一批出口公司,那邊已用這個鍵(:160、:203)〔查證〕,不另開第三個設定鍵。
4. `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Model\Entity\Invoice\ExportInvoiceDetailEntity.cs`:在 `TOTAL_AMT`(:14)之後加 `public string FREE_SAMPLE { get; set; }`。SP 本來就回傳這一欄(`CAP_GET_INVOICE_EXPORT_DETAIL.sql` 第 46 行),只是類別沒有接。〔查證〕 `FACTORY_NO` 類別已經有(:11)。
5. 本項已實作在 `9030267`,當時清單只有 `"Complete"`〔查證:`PBSCContext.cs:1504`〕。改成上一步的四種階段(另一個 commit)。`EXPORT_REFERENCE` 結尾是 S 的 CAP# 不排除,不要照 Trading 加 `NOT LIKE '%S'`(:1079)。理由:BOL 到 Importing、發票 Closed 就要能匯入;S 結尾不排除,否則沒有船後資料。

**不要做的事**

- 不要加 `SHIP_TO_STATE IN (ImportDC)` 或 `IsImportByDC` 的條件:那是美國 DC 付款的條件,出口發票的付款方是 SGMV(母方針 §4.1.1)。
- 不要在查詢裡排除 `PO_HEADER.FREE_SAMPLE = 1`:Free 改在明細逐列判斷(§2.2)。整張都是 Free 的發票會走零金額路徑、留下匯入歷史,事後查得到;在查詢排除就什麼紀錄都沒有(母方針 §六 #5 列為實作時定,這是本包的做法)。
- 不要動 `GetImportInvoiceListByTemporarily()` 裡的 `tradingInvoceType`(:39-44)與設定鍵 `Trading.InvoiceType`:Lib 內這個變數只出現在 :39、:41、:43,沒有查詢用到它,改了對匯入沒有作用(母方針 §2.2、§4.2)。

**怎麼測**

1. 用分工總表 §2.1 的 MSBuild 指令編 `PBSC_C_AP_InvoiceImporter_Lib` → 成功。
2. 把「要改的地方」第 3 步的 SQL 換上參數(`'SGMV'`、四種階段、`'2023-12-01'`、30)在 DEV 的 capbarbell 庫執行 → 每一列都是 TYPE = EXPORT、TRADING_COMPANY = SGMV;把 30 換成 999 → 張數等於 T1 B1 中這四種 `EBWF_STAGE` 的合計,且包含 CAP# 結尾是 S 的發票。
3. 設定為空時不查詢的行為要透過 agent 執行,在 T4 測。

**背景**

母方針 §4.1.1(做法 B)、§4.1.3、§4.2。出口發票現在進不了 AP:舊流程的候選清單 `GetImportInvoiceListByTemporarily()` 的 `[CHECK]` 聯集(:75-130)列的型別沒有 `EXPORT`。〔查證〕 母方針 §4.1.1 寫「`TRADING_COMPANY = 'SGMV'`、不用名單」,§4.2 又要 `Export.TradingCompany` 設定;本包用設定值清單,本期只有 SGMV,兩者結果相同。

### T4 Importer:新出口發票 agent 建 Payable 與工廠別金額

**要做什麼**

一支走重構後流程的出口發票 agent `ExportInvoiceAgent_Asia`,把 T3 列出的出口發票建成「Trading 公司付給出口公司」的 Payable:明細的單價與金額照 PBSC 合同畫面的算法(§2.2),表頭金額是合同金額 G,並在同一個交易寫各工廠的 G、H。舊流程裡走不到的出口發票分支停用。這支 agent 已經做好,這次要改三處:單價與金額的算法(第 9 步)、拿掉合同延伸列的寫入(第 2 步、第 4 步之 13)、拿掉寫 BOL 對照的呼叫(第 4 步之 13)。

**改完使用者看到什麼**

- 匯入程式跑完後,「AP Invoice (Add/Edit)」選 Company = SGMV 看得到新的 Draft Payable:Vendor 是出口公司、Invoice # 是出口發票的 Customer Invoice No.、Reference 是 CAP#、Invoice Date 是 B/L Date、幣別 RMB、金額是合同金額 RMB。
- 預期中的差異:金額比 PBSC 出口發票上的明細金額加總小,約是它的 89%(退稅率 13%、利潤率 1% 時)。這是合同金額,是 SGMV 實際要付的錢,也等於大胖子表的 G。
- Payable 的每一筆明細,單價和金額與 PBSC 合同畫面(PBSC 站台的 `Module/ExpDoc/ExpDoc4NBCP4RMB.aspx`)的同一列相同。
- 免費樣品與品類 `PDRF` 的列:明細看得到數量與單價,金額顯示 0,不算進表頭金額。發票有這種列時,表頭金額會比合同畫面的 Total 少掉這些列的金額(§2.2)。
- 樣品單的出口發票照常建 Payable(§2.2)。
- 金額為 0 的發票不建 Payable,但匯入歷史留一筆,備註 `Payable amount is zero`,之後不再處理。
- 找不到收款方、品項或科目,或這張發票要用到本包沒有實作的舊算法時,不建 Payable,執行紀錄有一筆 Warn,下一次執行會再試。
- 北美與其他既有匯入的結果不變。

**資料範例**(延續 §2.1、§2.2 的示意值)

- `C_AP_Payable`:§2.1 的那一列,Amount = 12,692.04。
- `C_AP_Payable_Item` 三列:兩列 Type = 0(Quantity 100、UnitPrice 63.46017699;Quantity 50、UnitPrice 126.92035398),一列 Type = 1(免費樣品,Quantity 10、UnitPrice 71);Remark 例如 `JSCB / ITEM-A`(工廠／品項)。
- `C_PM_ExportInvoiceFactory` 兩列:JSCB 6,346.02、JSND 6,346.02。
- `C_AP_Payable_Import_History` 一列:SourceFromID = 600123、ImportType = Export。

**要改的地方**

前提:T1、T2、T3 完成。T7 完成前 SGMV 沒有科目,這支 agent 會停在第 4 步之 10 的 `COA not found`、不建 Payable,所以建立成功的測試排在 T7。

1. 新增 `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Interface\IExportInvoiceAgent.cs`:`public interface IExportInvoiceAgent : IInvoiceAgent { }`,namespace 與寫法照同資料夾的 `ITradingInvoiceAgent.cs`。
2. `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Data\PMExportInvoiceExtContext.cs`:`internal class PMExportInvoiceExtContext : AEPDbBase`,只留一個方法,開頭的註解是 `//PBSCC-6713, 2026-11-xx, Steve added. 與 Payable 同一個 TransactionScope;只連 AEP 庫`:
   - `public int CreateFactory(Guid payableUID, string factoryNo, string localCurrency, decimal contractAmountLocal, decimal contractAmountUSD, string user)`:`INSERT INTO C_PM_ExportInvoiceFactory ([UID], PayableUID, FactoryNo, LocalCurrency, ContractAmountLocal, ContractAmountUSD, CreatedOn, CreatedBy, ModifiedOn, ModifiedBy) VALUES (NEWID(), @PayableUID, …, GETDATE(), @User, GETDATE(), @User)`。`localCurrency` 傳 `Payable.Currency`,參數用 `DbString`(`IsAnsi = true`、`Length = 10`,和欄位的 varchar(10) 一致)。一家工廠呼叫一次,不用批次寫入(批次寫入會讓連線一直開著,交易會升級,分工總表 §2.9)。
   - 現在的檔案另有一個寫 `C_PM_ExportInvoiceExt` 的 `Create` 方法,整個方法刪掉(那張表已取消,§2.3)。類別名與檔名不改:T8 也用這個類別。

   以 `this.Execute(sql, new { ... })` 執行並回傳影響筆數。呼叫端用 `using (var context = new PMExportInvoiceExtContext())`。只用 `Execute`,原因見 §2.4。放獨立的檔而不加在 `AEPContext.cs`,讓 Importer 端的 `C_PM_` 資料存取各包一檔,合併時不撞。
3. 新增 `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Model\InvoiceAgent\ExportInvoiceAgent_Asia.cs`:`public class ExportInvoiceAgent_Asia : AbstractInvoiceAgent, IExportInvoiceAgent`。類別名照同資料夾 `DebitMemoInvoiceAgent_Asia`、`TradingInvoiceAgent_NorthAmerica` 的慣例以 `AgentManager` 的群組鍵當後綴;不用 SGMV 當後綴,因為要匯入哪些 Trading 公司由設定決定。骨架照 `TradingInvoiceAgent_NorthAmerica`:
   - `DoWorkFlow()`(:17-30)、`CollectData()`(:568-575)、屬性區(:646-665)照抄。
   - `GetSourceData()`:改呼叫 T3 的 `Get_Export_Invoice()`;整段包 try/catch,例外時 `this.Log(..., LogType.Error, "")` 後結束、不往外丟(這支排在 `RefactoryProcess` 最後,丟出去 exe 會直接結束)。〔推導〕 `Config.Export_TradingCompany` 為空或 `Config.Export_Import_StartDate` 為空字串時,記一筆 `LogType.Warn`。
   - `FilterData()`:保留「0. 指定特定條件過濾的發票」(:591-603)與「2. 過濾掉已經匯入過的發票」(:609-616,`ImportType` 改成 `ImportType.Export`);不要第 1 段(DC 時間)與第 3 段(DR 的 DC)。
4. `ExportInvoiceAgent_Asia.Execute(string InvoiceNo)`:整個方法包在 try/catch,catch 照 Trading :557-560 呼叫 `this.ExceptionLog(ex, InvoiceNo, "ExportInvoiceAgent_Asia.Execute")`。之 1 到之 12 的 PBSC 與 AEP 讀取全部在交易開始前做完。依序:
   1. 表頭:`pContext.GetInvoiceInfo(InvoiceNo).FirstOrDefault()`。前提是表頭不為 null、`TRADING_COMPANY` 不為空、且在 `Config.Export_TradingCompany` 裡;不符合就記 `LogType.Info` 後 return。不要沿用既有 agent「`SHIP_TO_STATE` 不為空」的前提(Trading :50):出口發票的付款方跟目的地 DC 無關。
   2. 付款方:`aContext.GetGroupMapping(_invoiceHeaderInfo.TRADING_COMPANY)`;null 時照 `OceanInvoiceAgent.cs:51-54` 擲 `NullReferenceException`,訊息帶 Trading 公司代碼。
   3. 收款方:`aContext.GetParty(_invoiceHeaderInfo.VENDOR_NO, _groupmapping, InvoiceType.EXPORT)`(第四個參數用預設的 false)。null 時照 `FactoryInvoiceAgent.cs:113-120` 的格式記 `LogType.Warn`(Company、Vendor)後 return。T1 建好的三家都找得到;會走到這裡的通常是沒建 Party 的出口公司(例如 XMZT-E),每次執行會再試一次。
   4. 表頭欄位:`CUST_INV_NO` 空白時記 `LogType.Warn` `CUST_INV_NO is empty` 後 return,不建 Payable〔查證:現在的程式第 84～91 行〕。`PostDate = DateTime.Today`、`InvoiceDate = BILL_OF_LADING_DATE`、`ID = CUST_INV_NO`、`ReferenceID = EXPORT_REFERENCE`(CAP#)。`IsReversedInvoiceID`、`IsStopImporting`、`IsDefaultEmptyInvoiceID` 三個開關照 Trading :66-91,類型字串用 `ImportType.Export.ToString()`;console 設定的三個開關目前都沒列 Export,不會生效(`App.config` :66、:70、:75)。〔查證〕 `Status` 一律 `PayableStatus.Draft`(`IsDefaultEmptyInvoiceID` 分支本來也是 Draft)。
   5. 判重:`aContext.GetPayable(group, party, Payable.ID, Payable.ReferenceID)`。已有就記 `LogType.Info`(帶既有 Payable 的 UID 與狀態)後 return,不做任何更新。
   6. 付款條件:取 `pContext.GetInvoiceHeaderByExport(InvoiceNo).FirstOrDefault()` 的 `VENDOR_PAYMENT_TERM_STR`(出口公司沒有有效設定時 SP 回 `B/L + 0`;表頭查不到時用 `"B/L + 0"`),再 `aContext.GetPaymentTerm(字串, Payable.InvoiceDate, party.UID, group.GroupUID)`。找到與找不到的賦值照 `FactoryInvoiceAgent.cs:215-230`;折扣日與到期日照 `TradingInvoiceAgent_NorthAmerica.cs:180-191`,基準日是 InvoiceDate(B/L Date)。SGMV 群組沒有同 ID 的付款條件時 DueDays = 0,到期日等於 InvoiceDate。〔查證〕
   7. 付款對象與 RemitTo:照 Trading :105-141(`GetPayToInfo` 找代收方,找不到用出口公司本身)與 :195-204。
   8. 應付科目:`Companymanager.GetChartOfAccountByAP(group.GroupUID, party.UID).Content`。查不到就記 `LogType.Warn` `AP account not found` 後 return,不建 Payable、不寫匯入歷史,補好對照後下一輪自動匯入(T7);查到才設 `DebitAccountUID`。〔查證:現在的程式已是這樣寫,`ExportInvoiceAgent_Asia.cs` 第 187～194 行〕
   9. 幣別:`Currency` 取表頭 `FOREIGN_CURRENCY`,`TargetCurrency = "USD"`,`TargetExchangeRate = EXCHANGE_RATE`;不要用 Trading／Factory 的 `Ref_Exchange_Rate` 分支(Trading :152-161)。T1 的 B1 已查過:三家出口公司的出口發票全是 `RMB`,`Ref_Exchange_Rate` 不是 1 的張數為 0。不是 RMB 的發票記 `LogType.Warn` `Currency is not RMB` 後 return〔查證:現在的程式第 136～139 行〕,不要自己做代碼轉換。
   10. 明細:用第 9 步新查詢 `GetExportContractAmount` 回傳的列來建,一列查詢結果一筆明細(現在的寫法是用 `pContext.GetInvoiceDetailByExport(InvoiceNo)` 的列)。逐列:
       - 新查詢已經排除對不到 PBSC `PRODUCT` 的列(`PDER` 也在其中,第 9 步之 2),這裡不用再判斷 `PDER`。
       - `aContext.GetAPItem(new Guid(AbstractInvoiceAgent.CAP_GROUP_UID), PROD_ID)`:這個多載找不到品項會自己建(`AEPContext.cs:256-286`),只有建立失敗才回 null;回 null 時記 `LogType.Warn`(INV#、PROD_ID)後 return,整張不建。
       - `aContext.GetCOAItem(group.GroupUID, item.UID)`:回 null 時記 `LogType.Warn`(`COA not found`、INV#、PROD_ID)後 return,整張不建、不寫匯入歷史,下一次執行再試。
       - Free 列:新查詢的 `IsFree` = 1(所屬 PO 是免費樣品,或品類是 `PDRF`)時 Type = 1,否則 Type = 0。現在的寫法只看 `FREE_SAMPLE`(`ExportInvoiceAgent_Asia.cs` 第 400 行),`PDRF` 沒有算進去,要補。
       - `Quantity` = 發票明細的 `QUANTITY`,`UnitPrice` = 新查詢的 `UnitPrice`(§2.2 的單價);一般列與 Free 列都這樣放。其他欄位照 Trading :232-252;`Remark` 寫 `$"{FACTORY_NO} / {PROD_ID}"`,方便人工對回大胖子表的工廠列。
       - 表頭金額與工廠別金額用新查詢的金額加總(第 9 步之 3),Free 列不計。
   11. 表頭金額與建立者:`Amount = BalanceAmount = G`(第 9 步算出的整張合計);`CreatedBy`、`CreatedOn`、`ModifiedBy` 照 Trading :493-497。
   12. 金額為 0:照 Trading :499-503,`RefreshInfo(RefreshTypeEnum.ZeroPayableAmount, Payable)` 後 `Importmgmt.Create(GenerateImortHistoryData(vendorNo, _invoiceHeaderInfo, Payable, ImportType.Export))`,不建 Payable、不寫工廠別金額。
   13. 寫入:`TransactionScope` 選項照 Trading :509-512,範圍內只做下面這些,依序:
       1. `payablemgmt.Create(Payable)` 成功;
       2. 明細逐筆 `payablItememgmt.Create` 全部成功;
       3. 每家工廠 `PMExportInvoiceExtContext.CreateFactory(...)` 都回傳 1;
       4. `Importmgmt.Create(GenerateImortHistoryData(vendorNo, _invoiceHeaderInfo, Payable, ImportType.Export))`;
       5. `scope.Complete()`。

       現在的程式在建完明細之後有一段呼叫 `PMExportInvoiceExtContext.Create(...)` 寫合同延伸列,整段拿掉(那張表已取消,§2.3)。

       現在的程式在寫匯入歷史與 `scope.Complete()` 之間有一行 `WriteBOLMapping(_invoiceHeaderInfo, Payable, ImportType.Export);`(`ExportInvoiceAgent_Asia.cs` 第 335 行),要拿掉:用 `git revert ee4a624` 退掉那個 commit,不要手動刪。`dae6146` 改過同一段的註解(`PBSCB-XXXX D T8` 改成 `PBSCC-6713 T8`),revert 會在這裡衝突〔查證〕:衝突只在註解,解法是整段刪掉,包括 revert 想還原回來的佔位註解 `//PBSCB-XXXX D T8:在此呼叫 WriteBOLMapping(...)`,再 `git revert --continue`。上線挑 commit 時跳過 `ee4a624`,`dae6146` 也會在同一處衝突,照同樣方式解。BOL 與 Payable 的關係改用這裡第 4 步寫的匯入歷史(分工總表 §2.3)。退完後這個檔不再引用 `WriteBOLMapping`,工作包 B 的 T8 才能把那個函式從整合分支拿掉。

       任一步失敗:把哪一步、INV# 存進變數,不呼叫 `Complete`;離開 `using` 之後再 `this.Log(..., LogType.Warn, InvoiceNo)`(交易內不寫本機 log,§2.4)。匯入歷史一律用 `GenerateImortHistoryData`(`AbstractInvoiceAgent.cs:24-41`),不要像既有 agent 另寫私有的 `SetImortHistory`。
5. `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\AgentManager.cs`:在 `CreateInstance_DR2InvoiceAgent()`(:66-79)之後新增 `public IExportInvoiceAgent CreateInstance_ExportInvoiceAgent()`:`_GroupID` 等於 `_GROUP_ID_CHINA`(`"Asia"`,:92)時回傳 `new ExportInvoiceAgent_Asia()`,其他回 null;NOTE 註解寫「出口發票由 Trading 公司(Export.TradingCompany)付給出口公司」。用 Asia 的理由:
   - 這兩個鍵的意思是「付款方公司屬於哪一群」。Trading、DR1、DR2 只對 NorthAmerica 回傳,是因為付款方是美國公司(:40-42、:55-57 的註解)〔查證〕;出口發票的付款方是 SGMV,不是北美公司。
   - `CreateInstance_DebitMemoInvoiceAgent()` 在 Asia 分支的註解(:25-27)寫 EXPORT 要等 Trading 公司加入 AP 才導入,就是這一件。
   - `RefactoryProcess` 兩個群組各跑一次,只在 Asia 回傳就只跑一次。
6. `InvoiceImporter\PBSC.C.AP.InvoiceImporter\Program.cs` 的 `RefactoryProcess()`:在 DR2 那段(:83-92)之後、迴圈結束之前加一段,寫法照 :62-70:取 `agentMgr.CreateInstance_ExportInvoiceAgent()`,不為 null 就 `DoWorkFlow()`;開發用的 `AssignedBOLNumber`／`AssignedInvoiceNumber` 照其他段留成註解。
7. `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Model\InvoiceAgent\AgentMgmr.cs` 的 `Execute`:把 `EXPORT` 分支(:210-223,`else if (POInfo.TYPE == AbstractInvoiceAgent.EXPORT_INVOICE_TYPE)` 整段)註解掉,上方加一行 `//PBSCC-6713, 2026-11-xx, Steve modified. 出口發票改由 ExportInvoiceAgent_Asia(AgentManager)匯入,此分支停用`(格式照同檔 :41-42)。這個分支現在走不到(候選清單沒有 EXPORT,見 T3「背景」);停用是避免日後有人把 EXPORT 加進候選清單時兩條路同時匯入。註解後確認前一個 `else if`(:196-209)的大括號仍成對。
8. `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\PBSC.C.AP.InvoiceImporter.Lib.csproj`:在 Compile 清單最後加三行:`Interface\IExportInvoiceAgent.cs`、`Data\PMExportInvoiceExtContext.cs`、`Model\InvoiceAgent\ExportInvoiceAgent_Asia.cs`(已加)。
9. 單價與金額改成 §2.2 的算法。現在的寫法:`TryBuildItems` 把發票的 `UNIT_AMT` 直接當明細單價(`ExportInvoiceAgent_Asia.cs` 第 412 行),`AccumulateContractAmount`(第 428～445 行,由第 403 行呼叫)把非免費樣品列的 `QUANTITY × UNIT_AMT` 加總;算出來的是發票明細金額,不是合同金額。改法:
   1. 先查兩件事,結果附在回報裡(DEV 的 capbarbell 庫;DEV 沒有資料時請 Steve 在正式站查):
      - `SystemParameter` 裡 `ParamTypeName = 'InvoiceParameter4B'`、`Name LIKE 'NewRMBCalculation4%'` 的所有列(Name、DefaultValue、StartDate、EndDate、Active)。要知道 DJCP-E、TJZYJ-E 有沒有設定、從哪一天生效。
      - `Export.Import.StartDate` 之後,有沒有 DJCP-E 的出口發票 B/L Date 落在新算法生效日之前;TJZYJ-E 沒有設定時它的發票會走 §2.2 表格的第 4 列。
   2. `PBSCContext` 新增 `public List<ExportContractAmountEntity> GetExportContractAmount(string invNo)`,放在 `Get_Export_Invoice()` 之後。一次查詢回傳這張發票每一列明細算好的結果,欄位:`DETAIL_ID`、`PROD_ID`(`PO_INVOICE_DETAIL.DESCRIPTION`)、`PROD_CLASS`、`FACTORY_NO`、`QUANTITY`、`RuleNo`(套用 §2.2 表格的第幾列)、`IsFree`(第 1 列為 1)、`UnitPrice`(§2.2 的單價,小數 8 位)、`ContractAmountLocal`(這一列的金額,小數 2 位;Free 列回 0)、`ContractAmountUSD`(這一列的 H;Free 列回 0)。新增對應的類別 `Model\Entity\Invoice\ExportContractAmountEntity.cs`。
      - 單價與金額直接在 SQL 裡算,運算式與 `CAST` 的順序照合同畫面的查詢(`D:\Source Code\WEB\Ext2DevSite\Module\ExpDoc\ExpDoc4NBCP4RMB.aspx.vb` 第 893～908 行的 `COST` 與 `AMT`),不要搬到 C# 算:SQL 的 `CAST AS DECIMAL` 與 C# 的進位在中間步驟容易差 0.01。Free 列的 `UnitPrice` 回發票的 `UNIT_AMT`。
      - 範圍用 `PO_INVOICE_DETAIL.INV_NO = @InvNo`。合同畫面的查詢本來就以一張發票為範圍(第 807、836、943 行)。
      - 列的範圍照合同畫面:`INNER JOIN PRODUCT`、`PRODUCT_CLASS`(第 935～936 行),對不到品號的列不回傳。`PDER` 不在 `PRODUCT` 裡,也因此排除〔查證:DEV〕。
      - 一列發票明細只能回傳一列。合同畫面與 SP 都用 `DISTINCT` 加 `LEFT JOIN` 接成本與退稅率,同一個 `PO_CONTAINER_DETAIL.LINE_ID` 出現在多個櫃、或同一品號同一天有兩筆生效的 `TaxRate` 時會變成多列、金額被重複計算〔讀 SQL 推導,沒有用資料驗證〕。新查詢改用 `OUTER APPLY (SELECT TOP 1 … ORDER BY …)` 取成本與退稅率。
      - `FACTORY_NO` 的取法照 `CAP_GET_INVOICE_EXPORT_DETAIL.sql` 第 58～78 行:非 SET 品取 `PO_FACT_PO_HEADER.FACTORY_NO`,不是 FOB 的列記 `'N/A'`。
      - SET 組合品的工廠別金額照 Cover Sheet 的拆法(`D:\Source Code\~SQL\Procedure\Payment & Procurement\CAP_GET_COVER_SHEET.sql` 的 FacAmt:排除 SET 主件列,改算元件列,元件歸給自己的 `PO_DETAIL.VENDOR_ID`),不能整列歸給主件工廠:這一列的合同金額依各元件「成本 × 每組數量」的比例拆給元件工廠,主件工廠拿剩下的(含進位差),拆完加總等於這一列的金額。Payable 的金額與明細不變,只影響 `C_PM_ExportInvoiceFactory` 的分配〔查證:正式站 10 個 CAP#、42 個工廠列對大胖子表都在 0.01 以內,腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\PBSCC-6713_T7_查證_SET品依元件工廠拆分_正式站.sql` 與同名結果檔〕。
      - VAT、預設退稅率、利潤率、新算法開關、`SHIP_TO_STATE` 是整張發票共用的值,在同一個查詢開頭用變數算好(來源見 §2.2);出口公司取 `PO_INVOICE_HEADER.VENDOR_NO`。
      - `H`:非 Free 列 `ROUND(QUANTITY × UNIT_AMT ÷ 明細 EXCHANGE_RATE, 2)`,其餘 0(§2.5)。
      - 套用第 3 列(DJCP-E 舊算法)的列,以及套用第 2 列但成本接不上的列,`UnitPrice` 與 `ContractAmountLocal` 回傳 NULL。
   3. `ExportInvoiceAgent_Asia.Execute`:在交易開始前呼叫 `GetExportContractAmount`,第 4 步之 10 用它的列建明細。
      - 回傳 0 列,或有任何一列 `UnitPrice` 是 NULL(舊算法、或成本接不上)→ 記 `LogType.Warn`(INV#、原因、是哪些 `DETAIL_ID`)後 return,整張不建、不寫匯入歷史。
      - 否則 G = 非 Free 列 `ContractAmountLocal` 的加總、H = 非 Free 列 `ContractAmountUSD` 的加總;非 Free 列依 `FACTORY_NO`(空白記成 `'N/A'`)分組加總就是工廠別的 G、H。只有 Free 列的工廠不寫工廠別金額(現在的寫法也是這樣,第 400～408 行)〔查證〕。
      - 把 `AccumulateContractAmount` 改成只做這段加總,`TryBuildItems` 第 403 行的呼叫拿掉。
   4. 明細加總和表頭對得上,不用另外調整進位差。依據〔查證〕:
      - AP 的 Payable 畫面在送出與核准時檢查 Balance Remaining 等於 0(`PayableView.aspx` 第 882 行)。它的算法是表頭金額減掉各筆非 Free 明細的 `CAST(UnitPrice × Quantity AS DECIMAL(18,2))`(`PayableItemRepository.cs` 第 39 行、`PayableView.aspx` 第 1796～1816 行)。本步的表頭金額就是各列「數量 × 單價」進位到 2 位的加總,兩邊算法相同。
      - `C_AP_Payable_Item.UnitPrice` 是 `decimal(18,8)`(DEV 的欄位定義),放得下 8 位單價。
      - `PayableManager.cs`、`PayableItemManager.cs` 不會用明細重算表頭金額(以 `UnitPrice`、`Amount` 搜尋兩個檔)。
   5. 比對,結果附在回報裡:
      - 挑 DEV 上的 SGMV 出口發票至少 10 張(NBCP-E、DJCP-E 都要有,至少一張含 Free 列),開 PBSC 站台的 `Module/ExpDoc/ExpDoc4NBCP4RMB.aspx?INV_NO=<INV_NO>&VENDOR_NO=<出口公司>` 逐列比對:每一列的單價、金額與新查詢相同;合同畫面的 Total 減掉 Free 列的金額,等於新查詢非 Free 列 `ContractAmountLocal` 的加總。不相同的每一張都要找出是哪一列、哪一條規則造成,回報 Steve;不要為了對上而調整公式。
      - 對「一張 BOL 只有一張出口發票、沒有 CR／DR-EXPORT 套用到它的訂單、沒有 Free 列」的 BOL 執行 `EXEC CAP_GET_INVOICE_EXPORT_TOTAL_TOOL '<BOL_NO>', '<出口公司>'`,把 `TOTAL_AMT` 與新查詢加總不同的張數與差額列出來。進位順序不同,預期只差幾分,不用處理;差得多的要找原因。
      - 有被排除的列(對不到品號)的發票,列出發票號、品號與金額(§2.5)。

**不要做的事**

- 不要呼叫 `CAP_GET_INVOICE_EXPORT_TOTAL_TOOL` 來取金額,也不要照它「每一列先把成本乘上數量再換算」的寫法算金額(§2.2)。它只當第 9 步之 5 的參考。
- 不要用「金額 ÷ 數量」反推單價:會和合同畫面的單價不同(§2.2)。
- 不要為了讓表頭等於合同畫面的 Total 而把 Free 列算進金額,也不要改 AP 的 Free 機制(`PayableItemType.Free`、`PayableItemRepository.cs`、`JournalManager.cs`):Trading 發票也在用。
- 不要依訂單類型過濾:樣品單的出口發票照常建(§2.2)。
- 不要把 VAT、退稅率、利潤率寫成常數(例如 1.13、1.01):這些值會隨日期與品項不同。
- 不要實作 DJCP-E 的舊算法:遇到就不建、記 Warn、回報(第 9 步之 3)。
- 不要改、也不要刪 `ExportInvoiceAgent.cs`:第 7 步之後就沒有呼叫端,留著原檔。
- Importer 裡不要用 AP 五層這次新增或修改的成員;交易內不要讀 PBSC、不要 `this.Log`(§2.4)。
- 不要改 `AbstractInvoiceAgent.cs`,也不要把 SGMV 加進它的 `TRADING_INVOICE_TYPE*` 常數(:133-135)、不要動 `TradingInvoiceAgent.cs`(母方針 §4.2、§4.5)。
- 不要把 `GetParty` 的 `isAddParty` 改成 true:Party 由 T1 事先建好(母方針 §4.1.6)。
- 付款方找不到時不要退回用 `SHIP_TO_STATE` 找(母方針 §4.1.5)。
- 不要補「已有 Payable 時更新」的分支(母方針 §六 #7)。
- `Payable.InvoiceDate` 不要改放出口發票日期:它放 B/L Date。出口發票日期本包不存(§2.3)。

**怎麼測**(DEV)

單張測試用 ManualVersion:在它的 `Program.cs` 暫時加下面幾行,測完還原、不 commit(分工總表 §5)。ManualVersion 的 `China.ExportCompany.Period.MaxMonth` 是 3(`App.config:68`),測 2024 年的發票時暫時改大(例如 40),測完還原。

```csharp
var agent = new AgentManager("Asia").CreateInstance_ExportInvoiceAgent();
agent.AssignedInvoiceNumber = "<INV_NO>";
agent.DoWorkFlow();
```

1. 用分工總表 §2.1 的指令(輸出導到本包的 `_build`)編 `PBSC_C_AP_InvoiceImporter_Lib`、`PBSC_C_AP_InvoiceImporter`、`PBSC_C_AP_InvoiceImport_ManualVersion` → 0 個錯誤。
2. `new AgentManager("NorthAmerica").CreateInstance_ExportInvoiceAgent()` → null。
3. 挑一張 T3 查詢列得出的 SGMV 出口發票執行(T7 之前)→ 不建 Payable;本機執行紀錄(`App.config` 的 `LocalConnectionString` 指向的 SQLite 檔,表 `Trace_log`)有一筆 `COA not found` 的 Warn;下面的 SQL 查不到這張發票;再執行一次結果相同:
   ```sql
   -- DEV,AEP 庫
   SELECT * FROM C_AP_Payable_Import_History WHERE SourceFromID = '<INV_NO>' AND ImportType = 'Export';
   ```
4. ManualVersion 的 `Export.TradingCompany` 暫時清空執行 → 沒有查詢、`Trace_log` 有一筆 Warn;還原後把 `Export.Import.StartDate` 清空執行 → 同樣結果。測完兩個都還原。
5. 找一張 `TRADING_COMPANY` 不是 SGMV 的出口發票(T1 B1 的 SQL 換條件找),直接呼叫 `new ExportInvoiceAgent_Asia().Execute("<INV_NO>")` → 記 Info 後結束,AEP 庫沒有新資料。
6. `git diff main --stat` 與逐檔 diff → 既有 agent 沒有變動;`AgentMgmr.cs` 只有第 7 步的註解;`AgentManager.cs`、console 的 `Program.cs`、`PBSCContext.cs`、`Config.cs`、三個 `App.config` 只有新增。

Payable 建立成功、工廠別金額、重跑不重複、零金額、交易回復與 DTC 檢查在 T7 測(要先有科目)。單價與金額的比對在第 9 步之 5。

**背景**

母方針 §4.1.2～§4.1.7、§4.1.9、§六 #5～#8。金額的算法:2026-11-12 以正式站資料確認大胖子表的 G 不是發票明細金額加總,而是合同金額;匯入程式自己逐列算、依工廠加總、參數從 PBSC 讀、Payable 表頭金額等於 G(Steve 2026-11-13)。單價與每列金額以 PBSC 合同畫面為準、Free 列沿用 AP 既有機制、樣品單照常建(Steve 2026-11-17),理由是使用者拿合同和 AP 對照時每一列都要相同,而且做法要和 Trading、工廠發票的匯入一致。既有 `ExportInvoiceAgent` 的問題:金額用還沒賦值的欄位累加(`ExportInvoiceAgent.cs:146`,賦值在 :154-155)、金額為 0 時不留紀錄就跳過(:173)、付款方是目的地 DC(:40)。〔查證〕 `ReferenceID` 用 CAP#、`InvoiceDate` 用 B/L Date、初始 Draft 是母方針 §六 #8 的預設。

### T5 退掉先前的三個實體與兩個頁面

**要做什麼**

把先前在 `PBSC.C.AP` 做的三個 AP 實體(合同延伸欄位、收匯、工廠 Payable 擴充)與兩個頁面(收匯、工廠貨款資訊)退掉。本包在 `PBSC.C.AP` 只剩這一件事。

**改完使用者看到什麼**

- APMgmt 主畫面沒有 FX Receipt、Factory Payment Info 兩個頁籤(回到改之前的樣子)。
- 付款與 Payable 的操作都和 `main` 版相同。

**要改的地方**

1. 退掉先前的 commit(`PBSC.C.AP` 的 `PBSCC-6713` 分支),依序 `git revert 0471569`(改票號,改到下面兩個 commit 的檔案;不先退它,下一步一定衝突)→ `git revert f6eebe4`(兩個頁面與 APMgmt 頁籤)→ `git revert 37a3b39`(三個實體)。用 revert 保留歷史,不要改寫分支。退完後確認:
   - `APWebSite\Module\AccountsPayable\APMgmt.aspx` 沒有 `PBSCC-6713 開始`、`PBSCC-6713 結束` 的段落。
   - `APWebSite\Module\AccountsPayable\` 底下沒有 `FXReceiptMgmt.aspx`、工廠貨款資訊頁與它們的 `.cs`。
   - 四層專案沒有 `FXReceipt`、`PayableExt`、`ExportInvoiceExt` 的資料夾與檔案;`APObjectFactory.cs` 與四個 `.csproj` 和 A 包合進來之後的版本相同。
   - 用分工總表 §2.1 的指令編 `Lib\AEP_PBSC_C_AP_DI_Agent` → 0 個錯誤。

**不要做的事**

- 不要在付款資料表 `C_AP_Payment` 加手續費欄位,也不要改付款畫面:大胖子表的 N 用 PBSC 的參數、AD 這一期不取資料,沒有地方用得到(背景)。
- 不要改 `PaymentManager.cs`、`PaymentView.aspx(.cs)`:那些是工作包 A 改的檔。

**怎麼測**

1. 第 1 步的確認項目都通過;DEV 的 AP 站台打開 APMgmt,頁籤和 `main` 版相同。
2. `git diff main -- APWebSite\Module\AccountsPayable\PaymentView.aspx APWebSite\Module\AccountsPayable\PaymentView.aspx.cs AEP.PBSC.C.AP.Models\models\PaymentModel.cs` → 只有工作包 A 合進來的差異,沒有本包的。

**背景**

- 大胖子表用不到付款上的手續費:N(收匯手續費)讀 PBSC 的參數(Steve 2026-11-13);AD(匯款手續費)照 Fizz 會議紀錄第 90 行「AD 目前銀行免手續費也可預設隱藏」比照 H、I、L、P、Q 這一期不取資料(Steve 2026-11-16,待確認 CheckList 第 12 項)。2026 年與 2024 年的大胖子表 AD 欄也沒有出現過手續費〔查證:2026 年 2,056 列全空;2024 年 1,971 列中 5 列有值,都是「暂不付…」的文字〕。所以付款上不加手續費欄位。
- 銀行之後開始收費、報表要顯示 AD 時,再另外評估;可以參考的設計(一筆付款一個欄位、不產生分錄、Paid 後可補填)記在本檔附錄。

### T6 (已取消)付款畫面的手續費

付款畫面的手續費輸入欄這一期不做,理由見 T5 背景。保留節號,其他文件引用的編號才不會跑掉。

### T7 SGMV 科目與付款銀行帳戶:照會計科目表建,跑完整流程

**要做什麼**

照會計提供的 SGMV 科目表 `D:\Claude Cowork\BQL\Payment Mgmt\文中使用的會計科目 1 1.xlsx`,在 AEP 建 SGMV 的銀行帳戶、應付帳款、進貨科目,三家出口公司的應付科目對照與預設科目,再把匯入、付款整條流程跑一遍。只建流程會讀到的科目;表上其他科目等有功能要用時再加。

**改完使用者看到什麼**

- 匯入程式建得出 SGMV 的出口發票 Payable:表頭應付科目是該出口公司自己的 213xxx,明細科目是 5100 進貨。
- 付款畫面選 SGMV 時,Checking Account 下拉列出 111001～111008 八個銀行帳戶,沒有預選,由使用者自己選。
- 還沒建應付科目對照的出口公司,它的發票不建 Payable,記 Warn `AP account not found`,補好對照後下一輪自動匯入(T4)。

**資料範例**

| 科目 | 名稱 | 科目類型 | 幣別 | DefaultJournal | 用途 |
|---|---|---|---|---|---|
| 111001～111004 | 銀行存款-兆豐 USD／RMB／CAD／SGD | 1 Cash | 照名稱 | 0 | 付款銀行帳戶 |
| 111005～111008 | 銀行存款-花旗 USD／RMB／CAD／SGD | 1 Cash | 照名稱 | 0 | 付款銀行帳戶 |
| 213001／213002／213008 | 應付帳款-DJCP／NBCP／TJZYJ | 2 Accounts Payable | 空白 | 1 | 對到 DJCP-E／NBCP-E／TJZYJ-E(收款方對照 Type 3) |
| 5100 | 進貨 | 3 COGS | 空白 | 1 | 預設科目 Type 510 |
| 5120 | 進貨折讓 | 3 COGS | 空白 | 0 | CR-EXPORT 的明細科目(T8 第 7 步) |

**要改的地方**

1. 腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\建立_SGMV科目_AEP.sql`(AEP 庫,DEV 與正式站共用;`IF NOT EXISTS` 可重跑、包在一個交易、最後 SELECT 出 SGMV 的科目、預設與收款方對照):
   - `C_ChartOfAccount`(GroupUID = SGMV):上表 13 個科目。Type、DefaultJournal 的填法照 HKKW 同類科目;銀行帳戶的 DefaultJournal 全部 0,因為科目表沒有指定付給出口公司用哪一個。
   - `C_ChartOfAccount_Party_Relation`:三家出口公司各一筆 Type 3(Accounts Payable)。
   - `C_ChartOfAccount_Default`:只設 Type 510 → 5100。
   - 已有同編號、但科目類型不同的列時,腳本停下來,不覆寫。
2. 預設科目類型照程式實際會讀的決定〔查證:以 `ChartOfAccountDefaultType.`、`ChartOfAccount_Default` 搜尋 `PBSC.C`、`PBSC.C.AP`、`InvoiceImporter` 與目錄連結 `Common`、`Compulsion`、`WebAPI`、`Template` 的原始碼,以及 DEV AEP 庫的 `sys.sql_modules`;只有下面三種被讀〕:
   - 510(COGS):`ChartOfAccountItemRelationManager.GetChartOfAccountByCost`,品項沒有對照時取用並自動補對照。設 5100。
   - 210(A/P):`ChartOfAccountPartyRelationManager.GetChartOfAccountByAP`,收款方沒有對照時取用並自動補對照。科目表只有各出口公司自己的應付科目、沒有通用的,不設;沒有預設,新出口公司才不會被掛到別家的應付科目。
   - 230(Prepaid):`JournalManager.CreatePayableByApproved`／`CreatePayableByVoid` 只在 Payable 的 IssuedBy 與 PayTo 不同時讀,查不到就少寫那兩列 Prepaid 分錄、核准照常;`JournalManager.CreatePaymentByPaid`／`CreatePaymentByVoid` 與 `PayableManager` 只在預付款功能時讀,查不到會擋下並提示。科目表沒有預付科目,SGMV 不設(§2.5)。出口發票的 PayTo 取 PBSC 的付款對象,查不到才等於 IssuedBy(T4)。
   - 其他類型(100、110～113、211～213、220、410～412、511、512):沒有程式讀,不設。
   - 本包不處理付款手續費(T5 背景),所以手續費 6270、兌換盈益 7090、兌換損失 8060 不建。
3. 重載快取:`cacheReload.ashx?k=ChartOfAccount`、`?k=CashAccount`,或重啟站台。
4. 新增出口公司時,在腳本的對照表補一列(出口公司 Party ID、科目表上它的 213xxx),一起建科目與 Type 3 對照。

**不要做的事**

- 科目表沒有的科目不要自己決定,也不要借 HKKW 等其他公司的科目:付款方不同,分錄會記到別家公司。
- 不要設 Type 210 預設(第 2 步)。
- 不要事先大量建品項對照(`C_ChartOfAccount_Item_Relation`):匯入時依 510 預設自動補。

**怎麼測**(DEV)

1. 單張試匯(T4 的 ManualVersion 寫法),挑一張 2024 年、還沒匯入的 SGMV 出口發票 → 一列;PayBy = SGMV、IssuedBy = 該發票的出口公司、Currency = RMB、Status = 100(Draft)、ID = CUST_INV_NO、ReferenceID = CAP#、InvoiceDate = B/L Date;TargetExchangeRate = 表頭 `EXCHANGE_RATE`;工廠別金額的列數等於該發票非 Free 明細的工廠數:
   ```sql
   -- DEV,AEP 庫
   SELECT H.SourceFromID, P.UID, P.ID, P.ReferenceID, P.InvoiceDate, P.DueDate, P.Amount, P.Currency, P.TargetExchangeRate, P.Status,
          G.ID AS PayBy, I.ID AS IssuedBy,
          (SELECT COUNT(*) FROM C_PM_ExportInvoiceFactory F WHERE F.PayableUID = P.UID) AS FactoryRows,
          (SELECT SUM(F.ContractAmountLocal) FROM C_PM_ExportInvoiceFactory F WHERE F.PayableUID = P.UID) AS FactorySumLocal
   FROM   C_AP_Payable_Import_History H
          INNER JOIN C_AP_Payable P ON P.UID = H.PayableUID
          INNER JOIN Core_Group  G ON G.UID = P.PayByUID
          INNER JOIN Core_Party  I ON I.UID = P.IssuedByUID
   WHERE  H.ImportType = 'Export' AND H.SourceFromID = '<INV_NO>' AND H.Status = 1;
   ```
2. 對 PBSC 核對:Payable.Amount = FactorySumLocal = T4 第 9 步新查詢非 Free 列 `ContractAmountLocal` 的加總;非 Free 列依 `FACTORY_NO` 分組的加總 = `C_PM_ExportInvoiceFactory` 各列;表頭 `EXCHANGE_RATE` = TargetExchangeRate。到期日 = InvoiceDate + 該付款條件的天數。開這張發票的合同畫面(T4 第 9 步之 5 的網址):Payable 每一筆明細的 Quantity、UnitPrice 與合同同一列相同,Payable.Amount = 合同 Total 減掉 Free 列的金額。到 AP 開這張 Payable:Free 列的金額顯示 0,Balance Remaining 是 0.00。
3. 同一張再執行一次 → Payable、明細、工廠別金額、匯入歷史都沒有第二筆。
4. 零金額:找一張每列都是 Free 的 SGMV 出口發票(DEV 的 CAP# STX38-021、發票 670104 是 5 列都 Free〔查證:2026-11-17〕;執行前先確認還是這樣)執行 → 匯入歷史多一筆,`PayableUID` 全 0、`Remark` = `Payable amount is zero`;沒有 Payable 與工廠別金額;再執行不會多一筆。
   樣品單:試匯 DEV 的 CAP# STX25-0320(發票 667732,一列 Free、一列一般)→ Payable.Amount = 1,168,208.41;明細兩筆,Free 那一筆 Quantity 200、UnitPrice 0.01、Type 1;工廠別金額只有 SXLX 一列。
5. 交易沒有升級:在 T4「要改的地方」第 4 步之 13 寫完匯入歷史那一行之後,暫時加 `Console.WriteLine($"DTC check INV#{InvoiceNo}: {System.Transactions.Transaction.Current.TransactionInformation.DistributedIdentifier}");`,換一張未匯入的發票執行 → 印出全零的 GUID。印出非零,或卡住後出現分散式交易、MSDTC 相關錯誤 → 檢查交易內有沒有讀 PBSC、有沒有 `this.Log`、有沒有批次寫入;排除後仍是這樣就停下回報 Steve。不要在任何機器開 MSDTC。確認後刪掉這行、不 commit。
6. 交易回復:暫時在 `scope.Complete()` 之前丟一個例外(測完移除、不 commit),換一張未匯入的發票執行 → Payable、明細、工廠別金額、匯入歷史都沒有留下;例外記錄有 `ExportInvoiceAgent_Asia.Execute`。
7. 批次:ManualVersion 不指定發票跑 `DoWorkFlow()`(`China.ExportCompany.Period.MaxMonth` 暫時改大),匯入 2024 年 1～7 月的 SGMV 出口發票 → 抽幾張照第 2 步的方法核對;DEV 的 SGMV 出口發票大多不在 2024 年 1～7 月,所以和 2024 年大胖子表的比對改在正式站做:寫一支只讀腳本跑 T4 第 9 步的新查詢,抽 5 個 CAP#,把工廠別的 G 與 2024 年大胖子表同 CAP#、同工廠的 G 欄比對(差 0.01 以內算相同;有 Free 列的工廠會少掉 Free 列的金額),由 Steve 在 SSMS 執行,附空的結果檔;不一致的列出來回報。沒建成的發票(記了 Warn 的)依原因分類列出張數。
8. 科目:第 1 步的 Payable 表頭 `DebitAccountUID` 是該出口公司的 213xxx,明細 `CreditAccountUID` 全是 5100;原本沒有品項對照的品項,`C_ChartOfAccount_Item_Relation` 多出 CreatedBy = System、指向 5100 的列。
9. 付款:在 AP 把其中一筆 Payable 審核,並用 SGMV 付款到 Paid(「Payable (Approve/Print)」頁籤,Checking Account 選 RMB 銀行帳戶,例如 111002)→ 付款分錄是銀行帳戶貸、213xxx 借,`C_BankReconciliation` 掛同一個銀行帳戶,Payable 餘額歸零。

**背景**

母方針 §2.6、§4.2、§六 #1。

### T8 CR-EXPORT／DR-EXPORT 匯入:新開一支 agent

**要做什麼**

把出口公司開給 Trading 公司(SGMV)的 CR-EXPORT、DR-EXPORT 發票建成 AP 的 Payable:付款公司是 SGMV、對象是出口公司,CR 是負數、DR 是正數,金額直接用發票金額。大胖子表的 CLAIM 列與 ADD 加收列的 G 就是這些 Payable 的金額。

**改完使用者看到什麼**

- 匯入程式跑完後,「AP Invoice (Add/Edit)」選 Company = SGMV 看得到新的 Draft Payable:Vendor 是出口公司,CR-EXPORT 的金額是負的、DR-EXPORT 是正的。
- 每張新建的 Payable 有一筆建立者 System 的留言,內容是扣款或加收的原因,例如「MTIS-2206TX2 CLAIM DJCP(TJDC)(JSSX-26-038444IL)」。大胖子表 CLAIM 列的說明就讀這些留言(工作包 C T6)。
- 既有的 CR-FACTORY／DR-FACTORY 匯入(出口公司對工廠)不變。

**資料範例**(取自 2026-11-12 正式站查證)

| PBSC 發票 | 內容 | 建出的 Payable |
|---|---|---|
| CR-EXPORT,套用到 CA38-163 的訂單,有對應的 CR-FACTORY(工廠扣款 110,000) | 出口公司對 SGMV 扣 98,318.58 | SGMV 對該出口公司 −98,318.58;工廠別一列,工廠 = 發票的 `APPLY_FACTORY_NO` |
| CR-EXPORT 發票 1433869,套用到 HCH38-142 的訂單,沒有對應的 CR-FACTORY | 出口公司自己的扣款 136.87 | SGMV 對 DJCP-E −136.87;工廠別一列,工廠 = `APPLY_FACTORY_NO` = HBCA〔查證:正式站〕 |
| DR-EXPORT 發票 1404957「ADD DSDF DJCP TD37-176」,套用到 CA38-067 的訂單 | 加收 200 | SGMV 對 DJCP-E +200.00 |

**要改的地方**

前提:T4 完成(要用到同一套設定鍵與 `PMExportInvoiceExtContext`)、T7 完成(SGMV 要有科目)。

1. 先查資料,結果附在回報裡(DEV 的 capbarbell 庫;DEV 資料不足時請 Steve 在正式站查)。對象:`PO_INVOICE_HEADER.TYPE IN ('CR-EXPORT', 'DR-EXPORT')`、`STATUS = 'Closed'`、被套用訂單(`APPLY_TO` = `PO_HEADER.MARKS`)的 `TRADING_COMPANY = 'SGMV'`、B/L Date 在 `Export.Import.StartDate` 之後:
   - `VENDOR_NO` 是不是都是出口公司;`FOREIGN_CURRENCY` 是不是都是 RMB;`CUST_INV_NO` 有沒有空白。
   - `APPLY_FACTORY_NO` 有值與空白各幾張。
   - 發票自己的 `BOL_NO` 與被套用訂單所屬的 BOL 相同與不同各幾張。
   - 同一個 `APPLY_TO`(MARKS)對到幾張 `PO_HEADER`、幾個 Trading 公司(MARKS 不保證唯一)。
   - `PO_HEADER.EBWF_STAGE` 的取消值實際是 `Cancel` 還是 `Canceled`(兩支 SP 寫 `'Cancel'`,`PBSCContext.cs` 第 967、1037、1226 行寫 `'Canceled'`)。
   - 明細 `PO_INVOICE_DETAIL.DESCRIPTION` 的格式(是不是「品號: 說明」),以及明細金額加總與表頭是否一致。
2. `Model\Enums\ImportingType.cs` 的 `ImportType` 新增成員 `ExportClaim`,加 `PBSCC-6713` 註解。不能用既有的 `DebitMemo`:2021–2022 年舊的過渡期匯入(`DebitMemoInvoiceAgent5566`)用 `DebitMemo` 把同一種發票號寫進過匯入歷史,對到的是出口公司付工廠的 Payable(分工總表 §2.3)。名稱也不能以 `Export` 或 `DebitMemo` 結尾:三個設定鍵 `ReversedInvoiceID_ImportType`、`StopImporting_ImportType`、`DefaultEmptyInvoiceID_ImportType` 是用 `IndexOf("{名稱},")` 比對(`AbstractInvoiceAgent.cs` 第 66、88、100 行),結尾相同會互相命中。名稱會寫進匯入歷史,定了就不能改。
3. `PBSCContext` 新增 `public List<POInvoiceInfoEntity> Get_ExportClaim_Invoice()`,不要改既有的 `GetCRDRExportInvoice()`(第 919 行;它沒有篩 Trading 公司、起始日與出口公司都寫死、同一張發票會回多列、例外被吞掉)。條件:
   - `TYPE IN ('CR-EXPORT', 'DR-EXPORT')`、`STATUS = 'Closed'`、`APPLY_TO` 不空。
   - 被套用訂單:`PO_HEADER.MARKS = APPLY_TO`、未取消(取消值照第 1 步查到的寫),`TRADING_COMPANY IN @TradingCompanyList`(`Config.Export_TradingCompany`)。
   - 被套用訂單所屬 BOL(經 `PO_FACT_PO_HEADER`,未取消作廢)的 `EBWF_STAGE` 在 `_LIST_VALID_BOL_STAGE_FOR_EXPORT` 的四種階段內(T3)、B/L Date ≥ `Config.Export_Import_StartDate`;CAP# 結尾是 S 的不排除。設定鍵沿用出口發票的兩個,不另開:兩種發票是同一家 Trading 公司、同一段期間的事。
   - 每張發票只回一列(`SELECT DISTINCT` 發票層的欄位,或用 `EXISTS` 寫被套用訂單的條件),並帶出被套用訂單的 `TRADING_COMPANY` 與所屬 BOL 的 `EXPORT_REFERENCE`(CAP#)。同一張發票對到多個 CAP# 或多個 Trading 公司時(第 1 步會知道有沒有),這張不匯入、記 Warn,回報 Steve。
   - 設定為空時直接回空清單、不查資料庫(比照 `Get_Export_Invoice()`)。
4. 新增 `Interface\IExportClaimInvoiceAgent.cs`(空介面,比照 `IExportInvoiceAgent.cs`)與 `Model\InvoiceAgent\ExportClaimInvoiceAgent_Asia.cs`。骨架、交易寫法、log 與 null 檢查照 `ExportInvoiceAgent_Asia`;CR／DR 的處理參考 `DebitMemoInvoiceAgent_Asia`。`Execute` 依序(PBSC 與 AEP 的讀取都在交易開始前做完):
   1. 表頭 `GetInvoiceInfo`;TYPE 不是 CR-EXPORT／DR-EXPORT 就記 Info 後 return。
   2. 付款公司:用候選查詢帶出的被套用訂單的 `TRADING_COMPANY` 找群組(`aContext.GetGroupMapping`)。不要用 `GetInvoiceInfo` 回傳的 `TRADING_COMPANY`,那是發票自己那張 BOL 的訂單。
   3. 對象:`aContext.GetParty(VENDOR_NO, 群組, InvoiceType.EXPORT)`,不自動建 Party;找不到記 Warn 後 return。
   4. 表頭欄位:`Type = PayableType.DebitMemo`、`Status = Draft`、`PostDate` = 今天、`InvoiceDate` = 發票的 `INVOICE_DATE`、`ReferenceID` = 被套用訂單所屬的 CAP#、`ID` = `"{CUST_INV_NO}_CR_{INV_NO}"` 或 `"{CUST_INV_NO}_DR_{INV_NO}"`(帶 INV_NO 是為了不重號)。幣別、`TargetCurrency`、`TargetExchangeRate` 照出口發票(T4 第 4 步之 9),幣別不是 RMB 就記 Warn 後 return。
   5. 判重 `aContext.GetPayable`;已有就記 Info 後 return。
   6. 付款條件與到期日照 `DebitMemoInvoiceAgent_Asia`(固定字串 `"EMPTY"`,第 82、210～239 行)。它第 242～256 行「到期日早於設定日就不匯入」的限制是給工廠扣款用的,這支不套用。
   7. 應付科目照出口發票(T4 第 4 步之 8),查不到記 Warn 後 return。
   8. 明細:`pContext.GetInvoiceDetailData(InvoiceNo)` 交給 `DebitMemoInvoiceAgent_Asia.PayableItemConverter`(公開的巢狀類別,第 602～714 行)轉成 Payable 明細;CR 的單價乘 −1(它第 652 行的做法)。它第 641 行直接取 `coa.UID`,品項科目沒設好會丟例外:呼叫前先自己檢查,查不到記 Warn 後 return。
   9. 金額:`Amount = BalanceAmount` = 各列 `Round(Quantity × UnitPrice, 2)` 的加總。CR 是負數、DR 是正數。金額為 0 的處理照出口發票(留匯入歷史、不建 Payable)。
   10. 寫入(同一個 `TransactionScope`,依序):建 Payable → 建明細 → `PMExportInvoiceExtContext.CreateFactory(Payable.UID, 工廠, Payable.Currency, Amount, 0, AGENT_NAME)` 一列(工廠 = 發票的 `APPLY_FACTORY_NO`,空白記 `'N/A'`;USD 金額填 0)→ `Importmgmt.Create(GenerateImortHistoryData(vendorNo, 表頭, Payable, ImportType.ExportClaim))` → `Complete`。
   11. 寫一筆留言,放在交易完成(`Complete` 並離開 `using`)之後,不放在交易裡:
       - 內容:這張發票每一列明細的 `DESCRIPTION`(略過 `PDER` 與數量 ≤ 0 的列,和第 8 步一致),後面接括號加表頭的 `APPLY_FROM`(問題出在哪張訂單);多列時用「; 」串起來。例:發票 1478621 →「MTIS-2206TX2 CLAIM DJCP(TJDC)(JSSX-26-038444IL)」。`APPLY_FROM` 是空的就不加括號。
       - 寫法照 `DebitMemoInvoiceAgent_Asia.CreateComment`(第 527～547 行):`Subject`、`Content` 都放上面的內容,`BelongToType = BelongToTypes.Payable`、`BelongToUID` = 這張 Payable、`ResourceUID` 用它第 588～595 行同一個值(那裡的註解寫明要和 AP 畫面的 `_ResourceUID` 一樣,否則畫面看不到)、`CreatedBy` / `ModifiedBy` = `"System"`。那個方法是 private,在新 agent 裡另寫一個同樣的方法,不要改 `DebitMemoInvoiceAgent_Asia`。
       - 寫入失敗:記 `LogType.Warn`(INV_NO、Payable ID、回傳的錯誤),不影響已建好的 Payable。下一輪因為第 5 步判重不會再補寫,所以 Warn 要讓 Steve 看得到,由人工在 AP 補一筆留言。
       - 不放在交易裡的原因:它是呼叫外部服務,而 `DebitMemoInvoiceAgent_Asia` 第 375 行在交易內呼叫、又把回傳值寫回 `_isAllcomplete`,會蓋掉前面明細建立失敗的結果。
5. `AgentManager.cs` 新增 `CreateInstance_ExportClaimInvoiceAgent()`,只在群組鍵是 Asia 時回傳(比照 `CreateInstance_ExportInvoiceAgent()`);console 的 `Program.cs` `RefactoryProcess()` 在出口發票那一段之後加一段呼叫。Lib 的 `.csproj` 在 Compile 清單最後加新檔。
6. `FilterData()` 用 `GetImportHistoryData(ImportType.ExportClaim, …)` 濾掉已匯入的。
7. 會計科目(Steve 2026-11-16 定,照文中現行的做法):
   - 表頭應付科目照出口發票(第 4 步之 7),是該出口公司的 213xxx。
   - CR-EXPORT 的明細科目一律 **5120 進貨折讓**:第 8 步轉出明細後,把每一列的 `CreditAccountUID` 改成 SGMV 的 5120。5120 的 UID 在交易開始前用 Lib 自己的資料存取查(`C_ChartOfAccount` 的 `GroupUID` = SGMV、`ID` = `'5120'`、`Status` = 1),查不到記 Warn 後 return。依據:`CAP_GET_WEN_DATA_BY_TRADING_002_COST.sql` 第 197、297 行,CR-EXPORT 借 5120、一般出口發票借 5100〔查證〕。
   - DR-EXPORT(加收)的明細科目照出口發票(依品項對照,預設 5100)。那支 SP 只處理 EXPORT 與 CR-EXPORT,沒有 DR-EXPORT 可以對照;加收是多付的進貨成本,用 5100〔推導〕。

**不要做的事**

- 不要換算金額:CLAIM 列的 G 就是發票金額本身,不套 §2.2 的公式〔查證:2026-11-12 正式站,2026 年 DJCP 大胖子表 50 列 CLAIM〕。
- 不要在匯入時過濾「大胖子表沒有列出來」的發票:狀態 Closed、符合第 3 步條件的全部匯入,要不要顯示由報表決定。
- 不要改 `DebitMemoInvoiceAgent_Asia`、`DebitMemoInvoiceAgent5566` 與 `GetCRDRExportInvoice()`。
- 不要匯入 CR-SGMV／DR-SGMV(SGMV 開出的發票),那不是出口公司對 SGMV 的應付。
- 交易內不要讀 PBSC、不要 `this.Log`、不要呼叫外部 API(§2.4)。留言一定寫在交易之後。
- 留言不要用既有的「補扣 … ￥金額(CR amount)」格式:那段只有對象與金額,報表的 CLAIM 列本來就有這兩項,要的是原因。

**怎麼測**(DEV)

1. 編譯 `PBSC_C_AP_InvoiceImporter_Lib`、`PBSC_C_AP_InvoiceImporter`、`PBSC_C_AP_InvoiceImport_ManualVersion` → 0 個錯誤。
2. 第 3 步的 SQL 在 DEV 的 capbarbell 庫執行 → 每張發票一列,TYPE 只有 CR-EXPORT、DR-EXPORT,Trading 公司都是 SGMV。
3. 用 ManualVersion 單張試匯一張 CR-EXPORT → 下面的查詢一列:PayBy = SGMV、IssuedBy = 出口公司、Amount 是負的且絕對值等於 PBSC 發票明細 `ROUND(QUANTITY × UNIT_AMT, 2)` 的加總、ImportType = `ExportClaim`;工廠別一列,`ContractAmountLocal` = Amount:
   ```sql
   -- DEV,AEP 庫
   SELECT H.SourceFromID, H.ImportType, P.ID, P.ReferenceID, P.Amount, P.Currency, P.Type, P.Status,
          G.ID AS PayBy, I.ID AS IssuedBy, F.FactoryNo, F.ContractAmountLocal
   FROM   C_AP_Payable_Import_History H
          INNER JOIN C_AP_Payable P ON P.UID = H.PayableUID
          INNER JOIN Core_Group  G ON G.UID = P.PayByUID
          INNER JOIN Core_Party  I ON I.UID = P.IssuedByUID
          LEFT  JOIN C_PM_ExportInvoiceFactory F ON F.PayableUID = P.UID
   WHERE  H.ImportType = 'ExportClaim' AND H.SourceFromID = '<INV_NO>' AND H.Status = 1;
   ```
4. 試匯一張 DR-EXPORT → Amount 是正的。 第 3 步那張 CR-EXPORT 的明細 `CreditAccountUID` 全部是 SGMV 的 5120;這張 DR-EXPORT 的明細是 5100。
5. 留言:到 AP 開第 3、4 步建出的 Payable → 留言區有一筆 System 的留言,內容等於 PBSC 該發票明細的 `DESCRIPTION` 加上「(`APPLY_FROM`)」。DEV 找得到多列明細的 CR-EXPORT 時也試一張,內容用「; 」串起來。
6. 留言寫入失敗:暫時把設定檔裡留言服務的網址改成連不到的位址,再試匯一張 → Payable、明細、工廠別金額、匯入歷史都有建,log 有一筆 Warn 帶 INV_NO;測完改回。
7. 同一張再執行一次 → 沒有第二筆 Payable、工廠別金額、匯入歷史與留言。
8. 找一張 2021–2022 年、已經有 `DebitMemo` 匯入歷史的 CR-EXPORT 發票號(DEV 有的話)→ `SELECT ImportType, PayableUID FROM C_AP_Payable_Import_History WHERE SourceFromID = '<INV_NO>'` 會看到舊的那一筆;這支 agent 不會因為它而跳過,也不會動到舊的 Payable。DEV 找不到這種發票就記在回報裡。
9. `git diff` → `DebitMemoInvoiceAgent_Asia.cs`、`DebitMemoInvoiceAgent5566.cs` 沒有變動;`PBSCContext.cs`、`AgentManager.cs`、console 的 `Program.cs`、`ImportingType.cs` 只有新增。
10. 既有的 CR／DR-FACTORY 匯入跑一次(ManualVersion 取 `CreateInstance_DebitMemoInvoiceAgent()`)→ 行為與改之前相同。
11. 付款:第 3 步的 CR-EXPORT(負數)和同一家出口公司的一張出口發票 Payable 都核准後,放進同一張 SGMV 付款單付款 → 淨額為正就付得出去,不會被工作包 A 的淨額防呆(A 的 T17)擋下;付款後兩張的餘額都歸零。

**背景**

- 2026-11-12 正式站查證:大胖子表「CLAIM 工廠」列的 G 等於 CR-EXPORT 發票金額、Y 等於同一件事的 CR-FACTORY 發票金額;「CLAIM DJCP」與「ADD …」列只有 CR／DR-EXPORT、沒有對應的工廠發票。這些列放在發票 `APPLY_TO` 所屬的 CAP#,不是發票自己開在哪張 BOL。
- Steve 2026-11-12 決定本包擴大範圍匯入 CR／DR-EXPORT;2026-11-13 定做法:金額不換算、新開一支匯入、工廠別照樣寫一列、匯入歷史用新類別、不在匯入端過濾。
- `AgentManager.CreateInstance_DebitMemoInvoiceAgent()` 在 Asia 分支的註解(:25-27)寫 EXPORT 的部分要等 Trading 公司加入 AP 才導入,就是這一件。
- 寫留言是 Steve 2026-11-16 定的(待確認 CheckList 第 23 項):大胖子表 CLAIM 列要顯示原因,報表讀 AP 的留言,使用者事後在 AP 補的說明也會出現在報表上。原因的原文在 PBSC 發票明細的 `DESCRIPTION`;2026 年大胖子表 C 欄附註有 3 則就是這個格式加上括號裡的 `APPLY_FROM`(OCT 分頁 C29、C71、C72)。

### T9 Trading 公司導入 SOP:寫草稿

**要做什麼**

把「再導入一家 Trading 公司當付款方要做哪些事」寫成 SOP 草稿,交 Steve 修訂。這是文件工作:程式端已在 T3(`Export.TradingCompany` 設定)準備好,不需要再改程式。

**改完使用者看到什麼**

補寫 `D:\Claude Cowork\BQL\Payment Mgmt\docs\技術筆記-Trading公司導入AP.md`(草稿已經有了,還沒有 CR／DR-EXPORT 的內容);程式與畫面不變。

**要改的地方**

前提:T1～T8 做完(SOP 要寫實際做過的步驟與腳本)。草稿已涵蓋出口發票的部分,這次補上 T8 的 CR／DR-EXPORT(匯入類型 `ExportClaim`、CR-EXPORT 明細科目 5120),並把其他段落對照本版的 T2、T4、T7 更新。

1. 檔案類型用「技術筆記」:SOP 是之後可以重複使用的作法,符合技術筆記的定義;檔名照跨票文件格式 `<類型>-<主題>.md`,與同資料夾的 `技術筆記-PaymentMgmt開發環境.md` 一致。內容只寫通用步驟,不寫 SGMV 這次的數值與日期;本包的 SQL 腳本以完整路徑引用當範本。
2. 內容至少回答這幾題:
   - PBSC 端前提:該公司在 `VENDOR` 的 VENDOR_TYPE、STATUS、Visible;`PO_HEADER.TRADING_COMPANY` 會不會帶這個代碼。
   - AEP 端要建的資料與順序:`Core_Group` → `C_GroupMapping`(MappingName、MappingID 的填法)→ 出口公司 Party 與型別 → 付款條件 → 科目與預設科目 → 銀行帳戶 → 快取重載;每一步對應 T1、T7 的腳本。
   - InvoiceImporter 設定:`Export.TradingCompany` 加代碼、`Export.Import.StartDate` 怎麼決定;`China.ExportCompany` 不補 XMZT-E。
   - 會計前提:付給出口公司的科目與分錄;出口公司那一側有沒有對應的匯出程式。
   - 上線順序:先建表、跑資料腳本,再換程式(分工總表 §4)。
   - 驗證步驟:單張試匯(`AssignedInvoiceNumber`)、金額核對 SQL(T7「怎麼測」第 2 步)、與大胖子表逐週比對、確認北美匯入不受影響。
   - 不要做的事:不加 `AbstractInvoiceAgent` 的 Trading 常數、不改 `Trading.InvoiceType`(對匯入沒有作用)、不動 `TradingInvoiceAgent.cs`。
3. 套用 doc-conventions:抬頭含「最後修訂」;技術筆記不含單一事件的數值、日期與待決。

**不要做的事**

- 不要寫成 SGMV 的導入紀錄:那些在本工作包與 SQL 腳本裡。

**怎麼測**

假設要導入一家代碼 ABCD 的公司,只照草稿逐步走一遍 → 每一步都指得出要執行的腳本、要改的設定或要問的人。

**背景**

母方針 §4.5。母方針寫 SOP 本身由 Steve 另撰;本 Todo 產出的是給 Steve 修訂的草稿。

## 5. 跟其他包的關係

- 工作包 B:沒有相依。先前合進本包分支的 BOL 對照程式(工作包 B 的成果)要拿掉,順序是:本包先退掉 `ee4a624`(T4)→ 工作包 B 的 T8 在整合分支退掉它的 8 個 commit → 本包的 `InvoiceImporter` 再合一次 `feature/PBSCB-XXXX`,把那些退回帶進來(D 為了這件事合 feature 分支,是分工總表 §2.1「只合 main」的例外)。合併時 `PBSC.C.AP.InvoiceImporter.Lib.csproj` 會衝突:本包加的 3 行和工作包 B 的 4 行緊鄰,保留本包的 3 行。合完後確認 `FactoryInvoiceAgent.cs`、`AbstractInvoiceAgent.cs` 與 `main` 相同。
- 工作包 C:
  - 本包不改 C 的程式,也不改 AP API。大胖子表經 AP API 讀本包的資料(分工總表 §2.8);API 要怎麼查由 C 的負責人與 Steve 討論。表結構或下面保證的內容要改時,先通知 C 的負責人。本包保證:
    - 每張匯入成功的出口發票,匯入歷史有一筆 `SourceFromID` = PBSC 發票號、`ImportType = 'Export'`、`Status = 1`,指到它的 Payable。
    - 這些 Payable 的 `PayByUID` = Trading 公司(SGMV)的群組、`IssuedByUID` = 出口公司的 Party、`ReferenceID` = CAP#、`InvoiceDate` = B/L Date、`Currency` = RMB、`Amount` = 合同金額 G(不含 Free 列)、`TargetExchangeRate` = J。J 用哪一個匯率還沒定案(§2.2,待確認 CheckList 第 63 項),目前是出口發票匯率。
    - `C_PM_ExportInvoiceFactory`:這張發票有非 Free 明細的每家工廠一列(SET 組合品依元件工廠拆分,同 Cover Sheet,T4 第 9 步之 2),`ContractAmountLocal` 加總等於 `Payable.Amount`;`ContractAmountUSD` 是 H(報表這一期不讀)。沒有整張發票層級的延伸表:G、J 讀 Payable。
    - Payable 明細(`C_AP_Payable_Item`)的 Quantity、UnitPrice 與 PBSC 合同畫面相同;Free 列的 Type = 1、不計金額。
    - 每張匯入成功的 CR-EXPORT／DR-EXPORT,匯入歷史 `ImportType = 'ExportClaim'`;Payable 的 `Amount` 是發票金額(CR 為負)、`ReferenceID` = 被套用訂單所屬的 CAP#;`C_PM_ExportInvoiceFactory` 一列(工廠或 `'N/A'`)。
    - M(收匯日期)取 SGMV 付出口發票那筆付款的付款日,用既有的付款資料,本包不加欄位。
- 工作包 A:本包不改付款相關的檔案,和 A 沒有共用檔案;A 改的付款挑單、淨額防呆、作廢防護與付款分錄,本包不動。本包的 `PBSC.C.AP` 分支合進過 A 的程式,只有 T5 的 revert。`PayableModel.cs`、`JournalManager.cs`、`PayableView.aspx(.cs)` 是 A 的檔,本包不改。
- 工作包 E:沒有關係。E 改做在 PBSC,不取 AP 的資料。
- 上線:
  - 正式站依序:建 T2 的工廠別金額表 → 跑 T1、T7 的資料腳本 → 換 Importer 的 Lib(分工總表 §4)。AP 站台本包沒有改動,不用換。`Export.Import.StartDate` 正式站設在本包上線當週的 B/L Date;上線前已在 AP 以外付過款的出口發票不匯。正式站的大胖子表(工作包 C)晚於本包上線。
  - 上線分支只開 `InvoiceImporter` 的 `release/PBSCC-6713`,從 `main` 開,只挑本包自己的 commit;本包分支合進過工作包 B 的程式,不能直接拿來上線。T5 退完後本包在 `PBSC.C.AP` 沒有淨改動,不用開;現有的本機 `PBSC.C.AP` `release/PBSCC-6713`(只含原 T5、T6,沒有推上去)刪掉。
  - 正式站前置與腳本:
    - 先在正式站 AEP 跑 T1 檢查腳本的 A 段(HKKW 範本、EXPORT 型別、有沒有既有的 SGMV 群組、有沒有 MappingID 是空字串的群組、NBCP-E 群組有沒有 `B/L + 0`)。
    - T1、T7 的資料腳本要另出正式站版本:現在的 `建立_SGMV基礎資料_AEP.sql` 是 DEV 用的(`@User` 是 DEV 測試用名稱、Party 地址是從 DEV 抄的常值、最後自動 COMMIT、檔頭還寫「科目等會計回覆」)。
    - 每支腳本附一個空的結果 txt。
    - 正式站 exe.config 加 T3 的兩個設定鍵,放在最後一步(換完 Lib 之後)。
    - AP 站台重載快取:Group、Vendor、PaymentTerm、ChartOfAccount、CashAccount。
  - 權限:本包沒有新畫面,不用另外設定。SGMV 這家公司要讓哪些 AP 使用者看得到、SGMV 的付款由誰在 AP 登錄,由 Fizz 問會計(待確認 CheckList 第 59、60 項),答覆後由 Steve 在 AP 設定;沒設定會計就看不到、付不了,卡上線。

## 6. 完成標準

- T1:DEV 有 SGMV 的群組、對照、三家出口公司 Party(掛 EXPORT 型別)與付款條件;建立腳本可重跑;AP 公司下拉看得到 SGMV;檢查腳本結果已回報。
- T2:DEV 有 `C_PM_ExportInvoiceFactory` 與它的唯一索引;`C_PM_ExportInvoiceExt`、`C_PM_FXReceipt`、`C_PM_PayableExt` 已刪;舊算法的 4 張 Payable 已用新算法重匯。
- T3:兩個設定鍵在三個 `App.config` 都有;`Get_Export_Invoice()` 在 DEV 列得出 SGMV 出口發票;BOL 階段放寬為四種、CAP# 結尾是 S 的不排除。
- T4:三個專案編譯成功;`ExportInvoiceAgent_Asia.cs` 不再引用 `WriteBOLMapping`,也不再寫 `C_PM_ExportInvoiceExt`;明細的單價、金額與 PBSC 合同畫面逐列相同,Payable.Amount = 合同 Total 減掉 Free 列的金額,第 9 步之 5 的比對結果已回報;Free 列(含 `PDRF`)的 Type = 1;樣品單照常建;遇到舊算法或成本接不上的發票不建、有 Warn;既有 agent 除 `AgentMgmr` 的註解外沒有變動。
- T5:原 T5、T6 的三個實體與兩個頁面已退掉,APMgmt 沒有 FX Receipt、Factory Payment Info 頁籤;付款相關的檔案沒有本包的改動。T6 取消。
- T7:科目腳本可重跑;單張試匯建出正確的 Payable、明細與工廠別金額(與合同畫面逐列相同),AP 畫面的 Balance Remaining 是 0.00,應付科目是該出口公司的 213xxx、明細科目是 5100,重跑不重複,零金額留匯入歷史,交易沒有升級且失敗時整筆回復;2024 年 1～7 月批次匯入後抽查的 G 與大胖子表一致或差異已回報;用 SGMV 的 RMB 銀行帳戶付款到 Paid。
- T8:CR-EXPORT 建出負數、DR-EXPORT 建出正數的 Payable,匯入歷史類型是 `ExportClaim`,重跑不重複;既有的 CR／DR-FACTORY 匯入不受影響;第 1 步的資料已回報;CR-EXPORT 的明細科目是 5120、DR-EXPORT 是 5100。
- T9:SOP 草稿已交 Steve。
- 分支:本包分支合進整合分支最新版之後,`FactoryInvoiceAgent.cs`、`AbstractInvoiceAgent.cs` 與 `main` 相同。

## 7. 本包不做

- 海運匯入加 SGMV(`OceanInvoiceAgent._Trading_Companies`,`OceanInvoiceAgent.cs:377`):本期不做,另開票(母方針 §六 #10)。
- 付款流程本身(挑單、淨額、作廢、分錄):工作包 A。
- 付款的手續費欄位與輸入畫面:這一期不做(T5 背景)。
- 大胖子表、AP API 的端點、各欄怎麼分到報表的每一列與 GP:工作包 C。本包只讓資料存在。
- 收匯輸入畫面、工廠貨款資訊輸入畫面、`C_PM_FXReceipt`、`C_PM_PayableExt`、合同延伸表 `C_PM_ExportInvoiceExt`:已取消(§2.3)。
- AG(出口發票開具時間)、H、I、K、L、P、Q 的存放與輸入畫面:報表這一期不取這些欄(分工總表 §2.8);H、I、L、P、Q 這一期不取資料、不做輸入;K(自營匯率)這一期不做、報表留空白(待確認 CheckList 第 13 項)。
- BOL 對照、週次:已取消,改用匯入歷史與 PBSC 的函式(分工總表 §2.3、§2.5)。
- AA 工廠到票日期:工作包 F 在 AP 存到票日,工作包 C 接進報表(分工總表 §2.8)。
- DJCP-E 舊匯率算法的合同金額:不實作,遇到時不建 Payable 並回報(T4)。
- 已匯入的出口發票在 PBSC 改金額後同步更新:預設不補,AP 使用者手動處理(使用者還沒被告知這個做法)。
- HKTYH、HKKW、HKLC-US 出口發票的匯入與任何調整;XMZT-E 的 Party 與 `China.ExportCompany`。
- SGMV 只做 NBCP-E、DJCP-E、TJZYJ-E 三家出口公司(Steve 2026-11-09)。HBSZ-E、TWJH-E、IDBR-E、PKAM-E 的出口發票每一輪記 Warn `Some values are not allow`,是預期中的結果,不是缺陷。
- `ExternalDll\` 的 DLL 快照、`APWebSite\Bin` 的 DLL、各專案 `AssemblyInfo.cs` 版號:合併與部署時由 Steve 處理。

---
<!-- 以下為附錄:修訂紀錄。交付版可自此截斷。 -->
## 附錄. 修訂紀錄

- 2026-12-07 08:05:§2.2 與 §5 加註 J 合同匯率還沒定案(待確認 CheckList 第 63 項待回覆),這一期先照出口發票匯率交付;程式不動。同次 Steve 定(原話「都照建議」,依據 `PBSCC-6709_檢查-工作包中Claude補的內容.md` D-1、D-預1、D-2):出口發票 Payable 的 Invoice Date 放 B/L Date 照現況交付,要不要改回出口發票日交付後再議;任何一列算不出合同單價就整張不建照現況交付,另用 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\PBSCC-6713_查證_算不出合同單價的出口發票_正式站.sql` 在正式站算會碰到幾張,數量不是 0 再決定要不要處理。
- 2026-12-02 14:23:唯一索引的名稱前綴由 `UX_` 改成 `IX_U_`,照公司的 .NET 撰寫規範(Steve 2026-12-02 定,Payment Mgmt 範圍全部一起改;原本的 `UX_` 是寫文件時自己取的,沒有依據;Will 在 PBSCC-6714 T1、T2 的提問指出)。本檔改的是T2 的建表語法:`IX_U_C_PM_ExportInvoiceFactory_PayableUID_FactoryNo`。DEV 的 AEP 庫已經用舊名建好的索引要改名,改名前查到的還是舊名。
- 2026-11-25 09:01:§7 的 K 欄由「來源等待確認 CheckList 第 13 項」改成已定:這一期不做、報表留空白(Steve 2026-11-24 定;交付工作包 C 前的全面檢查,Steve 2026-11-25 同意:照建議全部改)。同一節「AA 工廠到票日期」由 E 改成工作包 F 存資料、工作包 C 接進報表(待確認 CheckList 第 11 項,Steve 2026-11-24 定到票日改存 AP 工廠發票層;09:03 改)。只改這兩句。
- 2026-11-18 13:56:幣別欄改名為 `LocalCurrency`(Steve 2026-11-18 指定,和 `ContractAmountLocal` 對應),`CreateFactory` 參數改名 `localCurrency`;型態、位置、值不變。程式在 InvoiceImporter `cc6431e`。
- 2026-11-18 13:50:`C_PM_ExportInvoiceFactory` 加 `Currency` 欄(varchar(10),放在 `FactoryNo` 之後,值 = `Payable.Currency`;Steve 2026-11-18 要求,`ContractAmountLocal` 名稱不變、不再限定 RMB)。§2.3 說明、T2 建表語法、T4 第 2 步 `CreateFactory` 簽章、T8 第 10 步呼叫跟著改。程式已在 InvoiceImporter `bcd925f`;DEV 加欄腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\PBSCC-6713_新增幣別欄_C_PM_ExportInvoiceFactory_DEV_AEP.sql` 待 Steve 執行。
- 2026-11-18 11:04:SET 組合品的工廠別金額改成依元件工廠拆分(Steve 2026-11-18 指出不能把錢都給主件工廠、要照 Cover Sheet;D 包已實作在 InvoiceImporter `630d960`)。起因:正式站比對時 CA36-089、CA36-120 的 SET 品整列歸給主件工廠 JSSF,大胖子表把元件 AHLT 的部分記在 AHLT。T4 第 9 步之 2 的工廠取法與 §5 給 C 的保證跟著改。
- 2026-11-18 10:10:更正今天修訂紀錄的時間。09:35 實為 09:00、11:45 實為 09:51(原本寫的是估計值,不是實際修改時間;以 git commit 時間為準)。內容沒有改。
- 2026-11-18 09:51:Steve 2026-11-18 對待確認 CheckList 定案,本文跟著改。第 47 項,Steve 原話「在 Importing 階段就可以匯入了，但要是 Closed 狀態。S 結尾的 CAP# 不排除。否則沒有船後資料」:T3 的 BOL 階段由只有 Complete 改成 Importing、Receiving、AP Review、Complete,S 結尾不排除(T3 已實作,要另改);T8 的候選查詢跟著改。第 46、48、49、59、60 項照建議:正式站起始日 = 上線當週;舊算法 4 張 Payable 在 T4 後清掉重匯(T2 新增第 5 步);刪 T2 三張表不用問 Will;SGMV 的 AP 使用者與付款登錄由 Fizz 問會計。
- 2026-11-18 09:00:依全面覆盤照事實修正,另把已列入待確認 CheckList 的項目改指題號。§3 commit 表補 `0471569`、`dae6146`、`324d93a`:照原寫法 revert 會衝突(在暫存複本模擬過),T5 改成先退 `0471569`,T4 寫明 `ee4a624` 衝突的解法。T4 第 4 步之 8 原寫「有值才設 `DebitAccountUID`(照 Trading)」,和 Steve 2026-11-09 的裁定與程式(第 187～194 行)不符,改成查不到記 Warn 不建;之 4 補 `CUST_INV_NO` 空白的處理(同日裁定,第 84～91 行);之 9 與 §2.5 改記 T1 已查出全是 RMB、程式已有 Warn。§2.5 拿掉 J 欄(待確認 CheckList 第 8 項已證實)。抬頭與 §3 原寫 T7 不用動,實際科目腳本還沒有 5120,改成要補並重測;T7 第 7 步和 2024 年大胖子表的比對改在正式站做(DEV 的發票大多不在那段期間)。T1 的〔推導〕改〔查證〕(2026-11-10 畫面實測)。T8 資料範例 1433869 的工廠改 HBCA(正式站查證);測試補一條和出口發票同付。T9 改成補寫已有的技術筆記。§5 release 只開 `InvoiceImporter`(原寫兩個 repo 各開一個,和同節「AP 站台本包沒有改動」矛盾),補正式站前置步驟與再合 feature 時的 `.csproj` 衝突。§7 第 13 項的範圍照 2026-11-13 更新,補 Steve 2026-11-09 的三家範圍裁定。
- 2026-11-17 16:06:Steve 2026-11-17 定四件事,本文跟著改。改版前的全文在 `D:\Claude Cowork\BQL\Payment Mgmt\docs\PBSCC-6709\_改版前_20261117\PBSCC-6709_工作包D-SGMV作為PayBy.md`。
  - 拿掉 `C_PM_ExportInvoiceExt`,只留 `C_PM_ExportInvoiceFactory`。理由:G、J 與 `Payable.Amount`、`TargetExchangeRate` 重複〔查證:DEV 4 筆相等〕;AG 在欄位盤點已定不實作;H、I、K、L 這一期不取資料;AG、H 在 PBSC 的出口發票上就有。原寫法:一張出口發票 Payable 一列,匯入時寫 G、H、J、AG,I／K／L 留空(「這次保留」見下方 2026-11-13 10:04 那筆)。改了抬頭範圍、§1、§2.1 範例、§2.3、§2.4、§2.5、§3、T2(改成刪三張,刪除腳本改名 `刪除_用不到的C_PM表_DEV_AEP.sql`)、T4(標題、第 2 步、第 4 步之 12～13)、T7 的查詢與核對、T8 第 4 步之 10、§5、§6、§7。
  - 明細單價與每列金額統一用 PBSC 合同畫面(`ExpDoc4NBCP4RMB.aspx.vb`)的算法:單價是每單位公式價(8 位),金額 = 數量 × 單價(2 位),表頭與工廠別用這些金額加總。原寫法:每列金額照 SP `CAP_GET_INVOICE_EXPORT_TOTAL_TOOL`(整列成本先乘數量再換算),明細單價放「這一列的 G ÷ 數量」、進位差放最後一列,並以 SP 的整張金額為比對基準。改的原因:以正式站 GA38-074 對合同畫面,18 列金額都相同,但原寫法的單價和合同不同(同一品項的兩列單價不一樣),使用者對照時會有疑慮。§2.2、T4(要做什麼、使用者看到什麼、資料範例、第 4 步之 10、第 9 步、不要做的事、背景)、T7 第 2 步改寫。§2.1、§2.2、T4 的示意金額改為 12,692.04(原本 §2.2 與 T4 是 12,763.04,§2.1 是 14,200.00,兩處不一致,一併改正)。T4 第 9 步之 4 原本的兩個「做之前先確認」已查完,改寫成依據。
  - 免費樣品與 `PDRF` 列沿用 AP 既有的 Free 機制:數量、單價照存,Type = 1,不計入表頭與工廠別金額;接受 `Payable.Amount` 比合同畫面 Total 少掉 Free 列的金額。原寫法:§2.5 預設照 SP「取單價本身(不乘數量)算進 G」,比對後回報。中間曾定「數量填 1、單價填金額」,查到 AP 已有 Free 機制後改定。現行程式只看 `FREE_SAMPLE`,T4 第 4 步之 10 補上 `PDRF`。
  - 樣品單(`ORDER_TYPE = 'SMP'`)的出口發票照常建 Payable。起因:DEV 的 STX25-0320 明細 `TOTAL_AMT` 全是 0、合同畫面顯示 Free of Charge;查證 AP 現有匯入沒有任何 SMP 過濾,DEV 已有 24 筆樣品出貨的發票建成 Payable。寫在 §2.2、T4、T7 第 4 步。
  - §2.5 另外拿掉兩個待回報項:「`INLAND FREIGHT` 的列 SP 會算進去」「預設退稅率取匯入當天的值」。合同畫面的取法與 SP 相同,以合同畫面為準後不再是差異;DEV 的 SGMV 出口發票沒有 `INLAND FREIGHT` 明細列〔查證〕。改列「對不到 PBSC `PRODUCT` 的列不建明細」(DEV 有 3 列)。「I、K、L 三欄留不留」隨延伸表取消一起拿掉。
- 2026-11-16 18:03:Steve 2026-11-16 定(待確認 CheckList 第 4 項):AP 的 SGMV 傳票不匯出到會計系統,AP 對 SGMV 只管付款;SGMV 的帳照現行由 PBSC 的 `CAP_GET_WEN_DATA_BY_TRADING_*` 產生文中匯入檔。§2.5 拿掉「CR／DR-EXPORT 用哪個科目回報 Steve 確認」、改寫成這個定案;CR-EXPORT 明細科目定為 5120 進貨折讓(照文中現行),T7 科目表加 5120、T8 第 7 步改寫並加測試;DR-EXPORT 維持 5100。原寫法:CR／DR-EXPORT 預設與出口發票相同科目,試匯後請 Steve 跟會計確認。
- 2026-11-16 17:21:拿掉付款手續費欄位(Steve 2026-11-16,待確認 CheckList 第 12 項):AD 照 Fizz 會議紀錄第 90 行這一期不取資料,N 已改用參數,`C_AP_Payment.RemittanceFee` 沒有用處。T5 改成只退先前的兩個 commit;T6 取消、保留節號;抬頭、§1、§2.3、§2.4、T7 第 2 步、§5、§6、§7 的手續費都拿掉。原設計:T5 在 `C_AP_Payment` 加 `RemittanceFee decimal(18,2) NULL`(可重複執行的 ALTER,檔 `TABLE C_AP_Payment.sql`)、`PaymentModel.cs` 加屬性;T6 在 `PaymentView.aspx` 的 Payment 對話框加 Remittance Fee 欄位與 Save 按鈕、`SetToPay` 複製該欄、新增 DirectMethod `SaveRemittanceFee`(只限 Paid、不可負數、空白存 0、不檢查關帳);不產生分錄。全文在 2026-11-16 17:12 版(本機 git)。
- 2026-11-16 17:12:T8 第 11 步 `ResourceUID` 的行號更正為第 588～595 行。
- 2026-11-16 17:11:T8 第 11 步由「不寫留言」改成「交易完成後寫一筆含原因的留言」(Steve 2026-11-16,待確認 CheckList 第 23 項):內容是明細 `DESCRIPTION` 加「(`APPLY_FROM`)」,失敗只記 Warn。同步改「改完使用者看到什麼」「不要做的事」「怎麼測」(加第 5、6 步,後面順延)與背景。原寫法:不寫留言,理由是交易內呼叫外部服務會蓋掉失敗結果;改放交易外解決。
- 2026-11-13 15:36:大胖子表 N(收匯手續費)的來源改了(Steve 2026-11-13 於欄位 10 點討論定案,以 Fizz 會議紀錄第 97 行為準):N 用 PBSC 的參數(目前 20),每筆匯款只記一次、記在該筆匯款的第一列,由報表處理,不取付款上的 `RemittanceFee`。抬頭「阻擋」、§1、§2.3、T5 資料範例與背景、T6 自測第 9 步改寫。`RemittanceFee` 欄位與付款畫面(T5、T6)照做,AD 仍用它。原寫法:「SGMV 付給出口公司的那筆付款,手續費就是大胖子表的 N」。未定:Excel 有 5 筆 N 是 10 不是 20,原因待 Sarah;若每筆金額不固定,N 可能改回取付款上的欄位。
- 2026-11-13 15:25:`PBSC.C.AP`、`InvoiceImporter` 於 2026-11-13 推上 GitHub(組織 `bltwcp-cap`,private),commit 編號全部換新;`PBSC.C.AP` 的分支改成正式票號(`feature/PBSCC-6709`、`PBSCC-6710`、`PBSCC-6712`、`PBSCC-6713`、`PBSCC-6714`),`InvoiceImporter` 的分支名沒改。本文的 commit 編號與分支名已換成新的;本附錄較早的紀錄保留當時的寫法,其中的編號是改寫前的。對照:`PBSC.C.AP` 見 `D:\Backup\PBSC.C.AP_GitHub前_20261113\commit_map.tsv`;`InvoiceImporter` 的舊 commit 用本機 tag `backup/pre-github-20261113/<分支名>` 找。`PBSC.C.AP` 的 `PBSCC-6713` 分支在 `04c1b61` 之上另有上 GitHub 時加的設定檔範本、README、CLAUDE.md 等 commit,程式沒有變。
- 2026-11-13 10:04:依架構調整(Steve 2026-11-12 定案)與 2026-11-13 定案的三項(G 的匯入算法、CR／DR-EXPORT 匯入、手續費不產生分錄)改版。
  - 取消:Factory Payment Info 頁與 `C_PM_PayableExt`(AB 改用 AP 到期日、AD 改用付款的手續費);FX Receipt 頁與 `C_PM_FXReceipt`(收匯日期 = SGMV 付款的付款日、收匯手續費 = 付款的手續費、收匯金額報表算);原 T5(AP 五層新增 `ExportInvoiceExt`、`FXReceipt`、`PayableExt` 三個實體)與原 T6(兩個新頁與 APMgmt 頁籤)整段移除,換成付款加手續費欄位;原 T8(出口發票 Payable 呼叫工作包 B 的 `WriteBOLMapping`)取消,T8 改成 CR／DR-EXPORT 匯入。原 T5、T6、T8 的全文在改版前的備份 `D:\Claude Cowork\BQL\Payment Mgmt\docs\PBSCC-6709\_改版前_20261113\PBSCC-6709_工作包D-SGMV作為PayBy.md`。
  - G 的算法:原本是「算法甲」(非 Free 列 `QUANTITY × UNIT_AMT` 加總,同時是 Payable.Amount),並寫「比對結果支持算法乙時停下回報 Steve,四件事要先定:一張 BOL 多張出口發票怎麼分、Payable.Amount 與明細加總不相等時明細怎麼放、SP 會加進 claim 金額、工廠別怎麼拆」。2026-11-12 正式站 34 列確認大胖子表的 G 是算法乙;2026-11-13 Steve 定案改成逐列算。§2.2、§2.5、T4(要做什麼、資料範例、第 4 步之 10～13、第 9 步、不要做的事、背景)、T7 的核對步驟跟著改。
  - 範圍擴大:CR-EXPORT／DR-EXPORT 匯入(原本列在「本包不做」)。
  - 抬頭的相依(原:工作包 B)、阻擋、行號基準、範圍;§1;§2 開頭;§2.3(原四張表);§2.4(引用改為分工總表 §2.9);§3(加上已做過的 commit 對照);§5、§6、§7 一併改寫。
  - `C_PM_ExportInvoiceExt` 這次保留:G、J 在 Payable 上也有,但 AG 與 I、K、L 沒有別的地方放;I、K、L 留不留等待確認 CheckList 第 13 項。`Payable.InvoiceDate` 維持放 B/L Date。
- 2026-11-11 10:45:Steve 決定 SGMV 暫不設預付科目(Type 230),因為 SGMV 目前沒有預付款業務;§2.5 與 T7 由「待決定」改為「不設」。日後要用預付款功能時再請會計指定科目。DEV 其他群組的 230 多設 `2120-00 Prepaid-Others`(CAP-NB 為 `1151 预付账款`)〔查證〕。
- 2026-11-11 09:43:開票(主票 PBSCC-6709,本包子票 PBSCC-6713):檔名與資料夾改成 PBSCC-6709;本文要寫進程式、SQL 腳本與測試資料的票號(註解、`Refernce`、`<%-- … 開始/結束 --%>` 標記、CreatedBy 測試值)由暫用的 PBSCB-XXXX 改成各包子票號。worktree 路徑、分支名、`feature/PBSCB-XXXX` 照舊。
- 2026-11-10 18:36:Steve 決定報表 G～Q、AB、AD、AG 與 GP 改由工作包 C 接:C 是下游,直接讀本包的表,不另建 view(分工總表 §2.8、§4)。T10 整個刪除,內容(落點規則、GP、測試步驟)搬到工作包 C 新增的 T11;§2.5 那條「落到報表工廠列的預設待 Steve 確認」一起搬到工作包 C §2.6。抬頭的交付階段、相依、阻擋、行號基準、範圍,§1、§2、§2.3、§3、§5、§6、§7,以及 T1(B5)、T6、T7、T8 提到 T10 的句子一併改。
- 2026-11-10 11:30:Steve 確認 `D:\Claude Cowork\BQL\Payment Mgmt\文中使用的會計科目 1 1.xlsx` 就是會計提供的 SGMV 科目表,T7 不再等會計回覆。T7 改寫為照這份表建科目:銀行帳戶 111001～111008(DefaultJournal 全 0,付款時使用者自己選)、213001／213002／213008 與 Type 3 對照、5100 與 Type 510 預設;預設科目類型改為照程式實際會讀的決定(只設 510;210 照 2026-11-09 裁定不設;230 科目表沒有,待 Steve 決定),原第 1 步「問會計」、第 4 步「DEV 暫掛測試用科目」與第 2 步「Type 210、510 與會計指定的其他類型」作廢。「怎麼測」補科目檢查(第 8 步),付款改用 RMB 銀行帳戶。抬頭、§1、§2.5、§3、T1「不要做的事」、T9 前提與 §6 的「等會計回覆」同步改寫。DEV 先前為跑通流程暫掛的假科目(`建立_SGMV假科目_DEV.sql`,ID `TMP-` 開頭)已移除,該腳本不再使用。

- 2026-11-09 16:25:Steve 裁定 `C_GroupMapping.MappingID` 照空字串定案,不改欄位定義。T1 原寫「MappingID 填 NULL」,實作時 DEV 該欄 NOT NULL 寫不進 NULL,D 包改填空字串;兩者在 Importer 行為相同(`string.IsNullOrEmpty`)。T1 資料範例、第 2 步、第 3 步改為空字串,第 2 步補空字串查群組會對到這一列、新程式要先擋空字串。下方 10:40 那筆的「填 NULL」作廢。
- 2026-11-09 10:53:依分工總表 10:45(實際時間)版 §2.1,建置改用輸出導到 `_build` 的指令,`APWebSite\Bin` 的處理改引用 §2.1,不在本包重寫。
- 2026-11-09 10:52:工作包 C 新增報表欄位依角色顯示(C T6,欄位組 BASE、FACTORY、EXPORT、TAX、GP),C 的 Todo 編號後移(React 改為 T7、退稅接線改為 T9)。T10 補上新接欄位要填的欄位組代號(引用工作包 C §2.3、§5)、`summary` 的 G、H 合計依角色輸出、角色設定的測試,並更新 C 的 Todo 編號。
- 2026-11-09 10:49:依分工總表 10:45、10:55 版修正。報表 G～Q、AB、AD、AG 與 GP 的接線改歸本包(新增 T10,排在最後;原最後一個 Todo 的 SOP 改為 T9);新增 `C_PM_PayableExt`(AB、AD)與 Factory Payment Info 頁籤;`C_PM_ExportInvoiceExt` 加 `ExportInvoiceDate`(AG),Payable.InvoiceDate 仍放 B/L Date;合併順序改 B → E → C → D,本包合併時頁籤放在 E 之前;補 A 的檔不改。為了報表一列一工廠與逐列 GP,新增 `C_PM_ExportInvoiceFactory`,在匯入時存工廠別 G、H(母方針與分工總表都沒有這張表,待 Steve 確認);出口發票與收匯值落到工廠列的規則、GP 缺值顯示是本包的預設(T10 第 3 步),待 Steve 確認。原「本包不做」裡的 AA／AB／AD、AG 兩條已由分工總表 §2.8 定案,改寫。
- 2026-11-09 10:40:初版。Steve 指示 Payment Mgmt 的待決先填預設、不逐條問,本包照母方針 §六 的預設寫。母方針標「實作時定」的項目,讀程式後給出以下做法(Steve 可推翻):
  - 關卡一用做法 B;`AgentManager` 群組鍵用 Asia;新 agent 新開類別,命名 `ExportInvoiceAgent_Asia`(母方針舉例的名稱是 `ExportInvoiceAgent_SGMV`;改用群組鍵當後綴,因為匯入哪些 Trading 公司由設定決定);`AgentMgmr` 的 EXPORT 分支同步註解;更新分支不補。
  - 不在查詢層排除 `FREE_SAMPLE`,改在明細逐列判斷(T3)。
  - 查詢的月數上限沿用 `China.ExportCompany.Period.MaxMonth`,不另開設定鍵(T3)。
  - `C_GroupMapping.MappingID` 填 NULL(T1)。
  - Importer 寫延伸表用 Lib 自己的 SQL,不用 AP 新類別(§2.4);交易規則依分工總表 10:30 版 §2.4(交易內不讀 PBSC、不寫本機 log),ORM 方法限制與部署 DLL 事實參照工作包 B §2.4 並重新比對 md5。
  - `C_PM_ExportInvoiceExt` 主鍵用 UID、`PayableUID` 唯一索引;`C_PM_FXReceipt.PaymentUID` 不設唯一(T2)。母方針 §4.3 表格的寫法與分工總表 §2.2、母方針 §六 #11 不一致,依後兩者,待 Steve 確認。
  - 收匯畫面一張 Payment 先只開一筆(T6),因為 §六 #11 的「支援多次收匯」與 §4.3.2 的 O 算法對不起來,待 Steve 確認。
  - `ReferenceID` = CAP#、`InvoiceDate` = B/L Date、初始 Draft 依 §六 #8 的預設;母方針 §4.1.7 本文建議 InvoiceDate 用 INVOICE_DATE,依 §六。
  - 建表腳本的建立／修改欄位型別與 B 的 `C_PM_BOL` 一致(四欄都 NOT NULL)。
