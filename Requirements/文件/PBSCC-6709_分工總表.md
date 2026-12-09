# PBSCC-6709 分工總表

> 最後修訂:2026-12-09 02:56

- 票號:主票 PBSCC-6709;子票 A=PBSCC-6710、B=PBSCC-6711、C=PBSCC-6712、D=PBSCC-6713、E=PBSCC-6714、會計清單與協調=PBSCC-6715;F(AP 到票日登錄)不另開子票,用主票 PBSCC-6709,靠分支名與包別 `F` 區分。新的 commit 訊息、程式註解、SQL 腳本的 `Refernce` 用各包子票號(F 用主票號加包別,§2.1);本資料夾與文件檔名用主票號。worktree 路徑 `D:\WT\PBSCB-XXXX\` 與開票前已做的 commit 訊息仍是暫用的 PBSCB-XXXX,不改。分支名:`PBSC.C.AP` 已改成正式票號(整合分支 `feature/PBSCC-6709`,各包分支 `PBSCC-6710`、`PBSCC-6713`;`PBSCC-6712`、`PBSCC-6714` 已不使用);C、E 做在 `PBSC.CAP.WebApi`,分支是 `feature/PBSCC-6712`、`feature/PBSCC-6714`;F 做在 `PBSC.C.AP`,分支 `PBSCC-6709-F-ReceivedDate`,開工時才建(工作包 F §3);`InvoiceImporter` 仍是 `feature/PBSCB-XXXX`、`PBSCB-XXXX-B`、`PBSCB-XXXX-D`。本文說「整合分支」時,指該 repo 的這一條。兩個 repo 都在 GitHub(組織 `bltwcp-cap`,private)。
- 母方針(設計與決策紀錄;內容衝突時以它們為準,並回報 Steve):
  - 架構調整:`D:\Claude Cowork\BQL\Payment Mgmt\docs\架構調整結論-PaymentMgmt.md`。它比下面五份新,說法不同時以它為準。
  - Phase 1:`D:\Source Code\AEP\PBSC.C.AP\docs\DISCUSSION_Prepayment_DebitMemo.md`
  - Phase 2:`D:\Claude Cowork\BQL\Payment Mgmt\docs\Phase2_BOL資訊導入_實作細節.md`(BOL 對照的設計已不採用,只剩會計月份的需求出處)
  - Phase 3:`D:\Claude Cowork\BQL\Payment Mgmt\docs\Phase3_大胖子報表功能_實作細節.md`
  - Phase 4:`D:\Claude Cowork\BQL\Payment Mgmt\docs\Phase4_SGMV作為PayBy就位_實作細節.md`
  - Phase 5:`D:\Claude Cowork\BQL\Payment Mgmt\docs\Phase5_退稅功能_實作細節.md`
- 行號基準:2026-11-09 的 `main`(InvoiceImporter 的 main 已比對過,等於正式版;PBSC.C.AP 的 main 是 PBSCC-6591 上線後基線)。
- 範圍:大胖子表系統化拆成六包。A、D 改 AP 系統與發票匯入程式,各在自己的 worktree 實作;B 只剩一張建在 PBSC 資料庫的會計月份表;C(大胖子表)、E(退稅)做在 PBSC;F 在 AP 加工廠到票日的登錄(AEP 一張新表、AP Invoice (Add/Edit) 頁籤加到票日功能),開工時建自己的 worktree 實作。
- A～E 五份工作包都已照架構調整結論改寫;工作包 F 沒有另外的方針文件,依據是待確認 CheckList 第 11 項。C、E 做在 PBSC,不使用 `D:\WT\PBSCB-XXXX\` 底下的資料夾;它們的工作環境寫在各自工作包的 §3。

## 1. 每人要看哪些文件

- 每包的實作者:自己的工作包 + 本表 §2。工作包第 2 節會列出要先讀本表哪幾節。
- 需要時再查:
  - 母方針(上面六份):想知道某個決定的理由,或發現工作包與方針說法不一致時。以方針為準,並回報 Steve。
  - `D:\Claude Cowork\BQL\Payment Mgmt\docs\交接摘要-PaymentMgmt.md`:專案現況、等外部回覆的題目。
  - `D:\Claude Cowork\BQL\Payment Mgmt\docs\技術筆記-PaymentMgmt開發環境.md`:2026-11-06 照舊架構(C、E 做在 AP)寫的,只剩 AP 系統怎麼建、怎麼跑的部分可參考;C、E 的開發環境看本表 §2.12。
  - Google 試算表「大胖子表 × 網頁 欄位對照表 (Payment Mgmt)」:報表各欄的定義與來源。
  - Google 試算表「待確認 CheckList (Payment Mgmt)」:各項待確認事項的回覆與定案。工作包 F 沒有母方針,依據是其中第 11 項。
- 本案沒有出影響範圍清單,QA 排測依各包的完成標準與方針的驗收條件。

## 2. 全案共用的觀念

### 2.1 工作環境:資料夾、分支與不能改的地方

用到的包:A、D、F(B 只有工作包 B 的 T8 會用到)。C、E 不在 Steve 的電腦上開發,只有最後一段「資料庫與執行」適用(DEV 測試鎖除外),其他看 §2.12

每包一個資料夾,排法跟 `D:\Source Code\AEP\` 一樣,因為方案檔用相對路徑引用旁邊的資料夾(例如 `..\Common\…`),少一個就編不起來。

| 包 | 資料夾 | 可以改(git worktree,自己的分支) | 只讀(git worktree,不掛分支) | 只讀(目錄連結,指回主目錄) |
|---|---|---|---|---|
| A | `D:\WT\PBSCB-XXXX\A\` | `PBSC.C.AP`(分支 `PBSCC-6710`) | `PBSC.C`(main) | Common、Compulsion、Log、Template、WebAPI、SSO、External_DLL |
| B | `D:\WT\PBSCB-XXXX\B\` | `InvoiceImporter`(分支 `PBSCB-XXXX-B`)。工作包 B 的 T8 退掉程式後不再使用 | `PBSC.C`(main)、`PBSC.C.AP`(停在基線 `4eeacfe`,沒有分支) | 同上,另加 `InvoiceImporter\packages` |
| C | (不使用。C 改的是 AP API、PBSC Web API、PBSC 站台與新的前端專案,見工作包 C 抬頭) | | | |
| D | `D:\WT\PBSCB-XXXX\D\` | `InvoiceImporter`(分支 `PBSCB-XXXX-D`)、`PBSC.C.AP`(分支 `PBSCC-6713`) | `PBSC.C`(main) | 同 A,另加 `InvoiceImporter\packages` |
| E | (不使用。E 改的是 PBSC Web API、PBSC 站台與新的前端專案,見工作包 E 抬頭) | | | |
| F | `D:\WT\PBSCB-XXXX\F\`(開工時才建) | `PBSC.C.AP`(分支 `PBSCC-6709-F-ReceivedDate`,從 `origin/main` 切,工作包 F §3) | `PBSC.C`(main) | 同 A |

規則與原因:

- **目錄連結就是主目錄本身,不准改裡面任何檔案。** 改了等於直接改正本,其他包也會吃到。需要改這些資料夾時停下來回報 Steve。
- **只讀的 git worktree 不要切分支、不要 commit。** 它固定在派工當下的版本,是為了讓各包編譯時看到同一份相依。
- **只在自己的分支 commit。** 訊息格式「<子票號> <包別> T<n>:<做了什麼>」,例如「PBSCC-6713 D T4:出口發票改用新算法」。程式內的異動註解寫子票號,例如 `PBSCC-6713`。F 沒有子票:訊息寫「PBSCC-6709 F T<n>:<做了什麼>」,程式註解寫 `PBSCC-6709 F`,SQL 腳本寫 `Refernce : PBSCC-6709 (F)`。不自行 push(要不要推送由 Steve 決定)、不 commit SVN(上線後才 commit)、不改 `AssemblyInfo.cs` 版號(合併時由 Steve 定)。
- **需要別包的成果時,不要直接合併別包的分支。** 要用已上線的成果,合 `main`(§4);開發中要拿別包的成果做整合測試,等 Steve 把那一包合進整合分支(`PBSC.C.AP` 是 `feature/PBSCC-6709`,`InvoiceImporter` 是 `feature/PBSCB-XXXX`)。只有為了整合測試才合整合分支;D 為了帶進工作包 B 的退回而合 `feature/PBSCB-XXXX` 是這種情況(工作包 D §5)。
- **兩個 repo 都在 GitHub,照各 repo 的 `README.md` 與 `CLAUDE.md` 做。** 含帳密的設定檔不進 git(`PBSC.C.AP` 有 5 個,`InvoiceImporter` 是各專案的 `ConnectionStrings.config`、`Secrets.config`),不要用 `git add -f` 加回去;已推上 GitHub 的分支不改寫歷史(不 rebase、不 force push);分支上只 commit 原始碼,不 commit `APWebSite\Bin` 裡自己編出來的 DLL,合併完成後由負責合併的人編一次再 commit;要不要推送由 Steve 決定。
- **建置:** classic .NET Framework 專案,不能用 `dotnet build`。用 VS2019 的 MSBuild 透過 `.sln` 加 `-t:<專案名>` 編,專案名的 `.` 換成 `_`;AP 方案的五層專案放在方案資料夾 `Lib` 底下,目標要寫成 `Lib\<專案名>`。**一定要把輸出與中間檔導到自己包的 `_build` 資料夾**,否則被引用的 Common、Compulsion 等專案會把編譯產物寫進主目錄(它們是目錄連結),幾包同時編還會互相鎖檔。以下指令 2026-11-09 在 A、B 兩包實測過,0 個錯誤:

  ```
  "C:\Program Files (x86)\Microsoft Visual Studio\2019\Enterprise\MSBuild\Current\Bin\MSBuild.exe" "D:\WT\PBSCB-XXXX\<包>\PBSC.C.AP\AEP.PBSC.C.AP.sln" "-t:Lib\AEP_PBSC_C_AP_DI_Agent" -p:Configuration=Debug "-p:Platform=Any CPU" "-p:OutDir=D:\WT\PBSCB-XXXX\<包>\_build\out\\" "-p:IntermediateOutputPath=D:\WT\PBSCB-XXXX\<包>\_build\obj\\" -nologo -v:m
  "C:\Program Files (x86)\Microsoft Visual Studio\2019\Enterprise\MSBuild\Current\Bin\MSBuild.exe" "D:\WT\PBSCB-XXXX\<包>\InvoiceImporter\InvoiceImporter.sln" -t:PBSC_C_AP_InvoiceImporter -p:Configuration=Debug "-p:Platform=Any CPU" "-p:OutDir=D:\WT\PBSCB-XXXX\<包>\_build\out\\" "-p:IntermediateOutputPath=D:\WT\PBSCB-XXXX\<包>\_build\obj\\" -nologo -v:m
  ```

  `_build` 在 repo 外面,不會進 git。要在本機跑 AP 站台測畫面時,把 `_build\out` 裡本包改到的 DLL 複製到自己 worktree 的 `PBSC.C.AP\APWebSite\Bin`;`Bin` 有進 git,這些 DLL 的變動不要 commit,合併時由 Steve 處理。正式版比對以 VS2019 為準,VS2022 編出的 lambda 名稱不同。
- **新檔案要手動加進 `.csproj` 的 `<Compile Include>`**,否則不會被編進去。

資料庫與執行:

- 各包共用測試機的 DEV 資料庫(AEP 與 capbarbell 兩個庫)。**不准連正式機**,任何正式機查詢(包括唯讀)都要先問 Steve。
- 各包的 `App.config`、`Web.config` 在 main 上已指向測試機。PBSC 的 WebAPI 要用測試機的 1234 埠;同一台的 9923 埠背後是正式資料庫,不要用。
- `PBSC.C.AP.InvoiceImporter.exe` 一執行就對設定檔指向的環境跑完整匯入,會寫 Payable、匯入歷史、發通知。測單筆用 `ManualVersion` 專案或 `AgentMgmr.Execute(bolNo, invoiceNo)`。
- Importer 的本機執行紀錄(SQLite)路徑寫死在設定檔,指向主目錄的 `Db\db.sqlite`。這只是執行紀錄,不影響資料。
- 新表的建表腳本放 `D:\Source Code\~SQL\~Table\TABLE <表名>.sql`(這個資料夾沒有 git,直接在主目錄新增自己的檔案,不改別人的檔)。DEV 上由該包自己建表;沒有建表權限就請 Steve 代建。
- DEV 上 Will 做過的退稅程式不在 git 的任何分支。把 A、D、F 部署到 DEV 的 AP 站台、或刪改 DEV 的 `C_PM_` 表之前,先經 Steve 跟 Will 確認,避免互相覆蓋。例外:工作包 B 的 T8、工作包 D 的 T2 刪自己那幾張已取消的 `C_PM_` 表不用問(Steve)。
- DEV 測試鎖與本機站台埠號照 `D:\WT\PBSCB-XXXX\_共用資源規則.md`:在 DEV 寫資料(手動測畫面或跑會寫資料的自動測試)前先拿鎖 `D:\WT\PBSCB-XXXX\_DEV測試中.lock`。

### 2.2 新表慣例

用到的包:B、D、E、F

- 前綴一律 `C_PM_`,建在 AEP 庫或 CAPBARBELL 都一樣。
- 不改 `C_AP_*` 既有資料表的結構是原則(理由:`C_AP_Payable`、`C_AP_Payment` 是 AP 全系統共用的表,動它們的回歸範圍遠大於新增表)。唯一的例外是 A 在 `C_AP_Payable` 加一欄「來源預付款」與一般索引(工作包 A T2),部署規則見 §4。
- 每張新表都要有五欄:主鍵 `UID uniqueidentifier`,以及比照 `PayableModel` 的 `CreatedOn`、`CreatedBy`、`ModifiedOn`、`ModifiedBy`。這是團隊規則,對照表也一樣。業務上不能重複的欄位組合用唯一索引擋,不拿來當主鍵。新增資料時 `ModifiedOn`、`ModifiedBy` 也要填。
- 跨模組關聯(例如指向 `C_AP_Payable.UID`)只做邏輯關聯,不加實體 FK 約束。
- 匯入時能算好的結果就在寫入時存下來,不在查詢時即時算,例如出口發票的合同金額(工作包 D)。
- 各包負責的表:

| 包 | 建立的表 | 資料庫 |
|---|---|---|
| B | `C_PM_AccountingPeriod`(會計月份,§2.10) | CAPBARBELL |
| D | `C_PM_ExportInvoiceFactory`(出口發票的工廠別合同金額) | AEP |
| E | `C_PM_TaxRefund`、`C_PM_TaxRefund_Factory`、`C_PM_TaxRefund_Invoice`、`C_PM_TaxRefund_Batch`、`C_PM_TaxRefund_BatchLine`、`C_PM_TaxRefund_Supplement`、`C_PM_TaxRefund_Param`、`C_PM_TaxRefund_DeclFormat`、`C_PM_Close` | CAPBARBELL |
| F | `C_PM_PayableReceipt`(AP 工廠 Payable 的到票日,一張 Payable 同時只有一筆有效列) | AEP |
| C | 不建表,只讀 | |

### 2.3 BOL 與 Payable 的關係:用 AP 的匯入歷史

用到的包:C(查詢)、D(匯入時寫入匯入歷史)

BOL 是一張提單;大胖子表的資料以 BOL 為單位取出。AP 的 Payable 不記自己屬於哪張 BOL,也不存 B/L Date、CAP#、Trading 公司這些 BOL 的屬性。**AP 不另建 BOL 表或 BOL 對照表**,做法如下:

- BOL 的屬性(CAP#、Trading 公司、B/L Date、出口公司)與 BOL 底下有哪些發票,都在 PBSC:`PO_BOL`,以及 `PO_INVOICE_HEADER.BOL_NO`。
- AP 匯入每張 PBSC 發票時,本來就會寫一筆匯入歷史 `C_AP_Payable_Import_History`:

| 欄位 | 內容 |
|---|---|
| SourceFromID | PBSC 的發票號 `PO_INVOICE_HEADER.INV_NO` |
| PayableUID | 這張發票建出或併入的 Payable |
| ImportType | 匯入類型,取 Importer 的 `ImportType` 列舉名稱 |
| Status | 1 是有效 |

- 所以從 BOL 找 Payable 的查法是:PBSC 依查詢條件找出 BOL 與底下的發票號 → 把發票號傳給 AP → AP 用 `SourceFromID` + `ImportType` + `Status = 1` 找到 Payable,再接付款資料。這段由工作包 C 在既有的 AP API(`PBSC.CapBarbell.Web.API.C.AP`)加端點完成。
- 本案會用到的匯入類型:

| 發票 | ImportType | 誰寫入 |
|---|---|---|
| 出口公司付給工廠的工廠發票 | `Factory_ExportCompany` | 既有的工廠匯入 |
| Trading 公司(SGMV)付給出口公司的出口發票 | `Export` | 工作包 D T4 |
| 出口公司開給 Trading 公司的 CR-EXPORT／DR-EXPORT | `ExportClaim`(工作包 D T8 新增) | 工作包 D T8 |

範例(示意值):

| PBSC | AP 匯入歷史 | AP Payable |
|---|---|---|
| BOL 3317484280705(CAP# CA36-011)底下的工廠發票 INV_NO 1000001 | SourceFromID = 1000001、ImportType = Factory_ExportCompany、Status = 1 | 出口公司付給工廠 F01 的 Payable P1 |
| 同一張 BOL 的出口發票 INV_NO 600123 | SourceFromID = 600123、ImportType = Export、Status = 1 | SGMV 付給 NBCP-E 的 Payable P2 |

讀匯入歷史時要知道的資料事實:

- 正式站 `Factory_ExportCompany` 的有效匯入歷史 67,981 筆(2021-07-06 起);發票號沒有空值;每張發票只對到一張 Payable;指到的 Payable 全部存在〔查證:2026-11-12 正式站〕。
- 索引 `IX_C_AP_Payable_Import_History_Import` 以 `SourceFromID` 開頭,用發票號查可以直接定位〔查證〕。一次查很多張時要整批查,不要一張發票查一次。
- **多張發票可能對到同一張 Payable。** 工廠匯入會把同付款公司、同工廠、同 CAP#、同 PO Marks 的後一張發票併進既有的 Payable。依發票號找到 Payable 之後要加總金額時,先以 Payable 去掉重複,否則同一張 Payable 會被算好幾次。
- **有些 Payable 沒有匯入歷史。** 工作包 A 的沖銷單是付款時由 AP 自己產生的,不是從 PBSC 發票匯入,用發票號找不到。所以某張 Payable 付了多少,要取它自己的付款明細金額,不要取整張付款單的總額(一張付款單可能同時含發票與沖銷單,實付是淨額)。
- 2021–2022 年有一批 CR-EXPORT／DR-EXPORT 發票號,曾被舊的過渡期匯入以 `DebitMemo` 類型寫進匯入歷史,對到的是「出口公司付工廠」的 Payable。用發票號查的時候一定要帶 `ImportType`,不要只比發票號。
- `PO_BOL.BOL_NO` 是單欄主鍵,資料無重複。同一個 CAP# 可能對到多張 BOL(通常是已取消的加上重建的),依 CAP# 彙總時要先加總再比。
- PBSC 有 461 張發票引用的 BOL_NO 在 `PO_BOL` 已找不到〔查證:2026-11-09〕。

### 2.4 (已取消)寫入 BOL 對照的共用函式

用到的包:無

原本由 B 提供 `WriteBOLMapping`、各匯入程式呼叫。§2.3 改用匯入歷史之後不需要了。已做好的程式由工作包 B 的 T8 退掉,D 的呼叫由工作包 D 的 T4 拿掉。匯入程式的交易規則搬到 §2.9。本節保留節號,避免其他文件引用的節號跑掉。

### 2.5 週次

用到的包:C

- 大胖子表的月份分頁是按週切的,報表要能依週查。一週算哪個會計月份由會計決定,見 §2.10。
- 規則是集團(CAP)週次:每週從週六開始、週五結束;每年 2 月 1 日所在的那一週是該西元年的第 1 週。所以 1 月的日期屬於前一年。例:2023-12-30 是 2023 年第 49 週、2024-01-05 還是 2023 年第 49 週、2024-01-27 是 2024 年第 1 週、2025-01-31 是 2024 年第 53 週。
- 直接用 PBSC 現成的函式,不另寫一份:`dbo.fn_getYearWeekNo`(日期 → YYYYWW)、`dbo.fn_getFirstDateByYearWeekNo`(YYYYWW → 該週第一天),原始碼在 `D:\Source Code\~SQL\Function\`;PBSC.CAP.WebApi 另有 `/Date/*` 端點。
- 依週查詢時,先把起訖週次換成日期區間再去比日期欄;不要對每一筆資料套 `fn_getYearWeekNo` 再比,那樣用不到索引。
- 兩個已知的坑〔由搜尋代理讀程式回報,未逐行複核〕:
  - Shipment Mgmt 的 ETD、BOL Date 篩選,結束端用「小於等於下一個週六」,會多包含下一週的第一天。大胖子表的 B/L Date 都是週六,照抄會多撈一週;結束端要用「小於」。
  - PBSC.CAP.WebApi 的 `DateService.cs` 第 419～441 行有一份沒在用的 C# 改寫版,2 月 1 日是週日的年份會算錯,不要照抄。
- 對得上 2024 年大胖子表:JAN 分頁(2023-12-30 起)是 2023 第 49～52 週,FEB 第 1 週(2024-01-27)是 2024 第 1 週。Excel 的 B/L Date 全是週六,也就是每週的第一天。

### 2.6 AP 站台共用頁面

用到的包:A、F

- 大胖子表與退稅改做在 PBSC 之後,C、E 不在 AP 站台的 `APMgmt.aspx` 加按鈕或頁籤;D 原本要加的收匯、工廠貨款資訊兩個頁籤也已取消(工作包 D)。
- `APMgmt.aspx` 與 `APMgmt.aspx.cs` 現在只有 A 會改(三個既有欄名與一行篩選,見 §5)。其他包要改這兩個檔,先回報 Steve。
- F 不改 `APMgmt.aspx`,也不另開新頁;到票日功能加在 AP Invoice (Add/Edit) 頁籤(`PayableMgmt.aspx`、`PayableMgmt.aspx.cs`):到票日欄、`Not received only`、套用與清除按鈕。A 在這兩個檔也有未上線的改動,兩包改的區塊不重疊,各在自己的分支改、整合時合併;各自改的區塊與注意事項見工作包 F §2.6。

### 2.7 AP 五層與共用登記點

用到的包:A、D、F

AP 系統分五層:Models(資料類別)→ InterfaceLayer(介面)→ BLL(業務規則)→ DAL(資料存取)→ DI.Agent(物件工廠)。

- A 不新增實體,改既有的 Payable、付款、分錄與三張報表查詢(工作包 A)。
- D 不新增實體、不改付款(Payment)。D 先前新增的三個實體(合同延伸欄位、收匯、工廠 Payable 擴充)與兩個頁面已取消,由工作包 D 的 T5 退掉。
- F 新增一個實體(到票日,類別名帶 `PayableReceipt`):各層的新檔放自己的子資料夾 `PayableReceipt\`,Models、InterfaceLayer、DAL、BLL、DI.Agent 五個 `.csproj` 只在清單最後加行。物件工廠先照工作包 F §2.5 的預設另開 `PayableReceiptFactory.cs`,不改 `APObjectFactory.cs`(A 在那個檔有未上線的改動)。
- 日後有包要在五層新增實體時:各層新檔案放自己的子資料夾,類別名稱帶實體名;四個 `.csproj` 的 `<Compile Include>`、`APObjectFactory.InitContainer()` 的登記與 `Create…()` 方法一律加在既有清單的最後面,不調整既有行的順序。
- `AEP.Compulsion` 的 `BelongToTypes` 列舉先前在主目錄新增了 `PM_BOL = 660`(原本給 E 在 AP 掛附件用)。E 改做在 PBSC 之後用不到;它在 SVN 是本機已修改、沒有 commit 的狀態,由 Steve 用 TortoiseSVN Revert 還原(工作包 B §7),各包都不要動它。

### 2.8 報表欄位的來源

用到的包:C、D、E、F

大胖子表各欄從哪裡取。所有欄位都由 C 接進報表;A、D、E、F 只負責讓資料存在。

| 欄 | 來源 | 由誰讓資料存在 |
|---|---|---|
| A～F(CAP#、Trading Co.、PO#、Fac.、E、B/L Date) | PBSC。C(PO#)同一 CAP# + 工廠有多張 PO 時併成一格:第一張寫全名,後面只寫最後一個 `-` 之後那段,用 `/` 分隔。E 只在轉艙列顯示原進倉工廠 PO(欄名 `Origin CAP PO#`),一般列空白;取法照待確認 CheckList 第 25 項查證過的一次查完的 JOIN(工作包 C T5),現有的轉艙 stored procedure 太慢不沿用 | 既有資料 |
| G 合同金額 RMB、J 合同匯率 | AP:出口發票 Payable 的金額(`Amount`)與匯率(`TargetExchangeRate`)。金額的算法與 PBSC 合同畫面相同;免費樣品與品類 `PDRF` 的列不計入(工作包 D §2.2) | D(T4) |
| 工廠別的 G | AP:D 的 `C_PM_ExportInvoiceFactory`,一張出口發票的每家工廠一列,加總等於 Payable 的金額 | D(T4) |
| AG 出口發票開具時間 | 不實作,欄位不列。AP 不存這個日期;日後要用時取 PBSC 出口發票的 `INVOICE_DATE` | 無 |
| CLAIM 列的 G | AP:CR-EXPORT／DR-EXPORT 匯入的 Payable | D(T8) |
| H、I、L、P、Q(美金交易才用到) | 這一期不取資料、不做輸入;欄位留著、預設隱藏、顯示空白。D 匯入時仍會在工廠別金額存 H(美金合同金額),報表這一期不讀 | 無 |
| K 自營匯率 | 這一期不做:欄位留著、顯示空白(待確認 CheckList 第 13 項) | 無 |
| M 收匯日期 | AP:SGMV 付出口發票那筆付款的付款日,不另外加天數(待確認 CheckList 第 26 項) | 既有資料(D 把出口發票匯進 AP 後才有這筆付款) |
| N 收匯手續費 | PBSC 的參數(目前 20;用哪個參數還沒定)。每筆匯款只記一次,記在該筆匯款的第一列;「同一筆匯款」用「出口公司 + M 收匯日期」來分(工作包 C §2.5)。不取付款上的手續費欄位 | C |
| O 收匯金額 | 報表算:G − N | C |
| R～X | 退稅(PBSC)。U～X 記在 BOL × 工廠,報表的工廠列直接對到;掛在 BOL 的補款報表先不計(工作包 E §5) | E |
| AA 工廠到票日期 | AP:工廠 Payable 的到票日,`C_PM_PayableReceipt` 有效那一筆的 `ReceivedDate`;使用者在 AP 的 AP Invoice (Add/Edit) 頁籤批次填。一列對到好幾張 Payable 時怎麼取,見工作包 C §2.5 | F(資料)、C(AP API 與報表) |
| Y 工廠貨款 | AP:工廠 Payable 的金額,依 CAP# + 工廠加總。狀態 `Status > 0`(待確認 CheckList 第 21 項);只算一般 Payable `Type = 0`(工作包 C §2.5) | 既有資料 |
| Z 出口起算付款日 | 報表在 PBSC 算,付款天數取 PBSC 的付款條件;大胖子表自己的規則待定案,見 §2.11 | C |
| AB 貨款預計支付日期 | AP:工廠 Payable 的到期日(Due Date);一列有好幾張時取最晚的一天(待確認 CheckList 第 15 項) | 既有資料 |
| AC 實際支付日期 | AP:工廠 Payable 的付款明細;該列的 Payable 全部付清才顯示,取最晚的付款日(待確認 CheckList 第 15 項) | 既有資料 |
| AD 匯款手續費 | 這一期不取資料;欄位留著、預設隱藏、顯示空白(Fizz 會議紀錄第 90 行:目前銀行免手續費) | 無 |
| AE、AF(GP) | 報表算 | C |
| 預付列 | AP:A 的預付款(Type 2)與付款;這一期列入,做法見工作包 C T11 | A(資料)、C(報表) |

- AP 的資料一律經 AP API 取(§2.3),PBSC 不直接連 AEP 庫。API 的端點規格由 C 的負責人自行決定(工作包 C §4 開頭)。
- 欄名、欄位定義與各欄的待確認事項,以 Google 試算表「大胖子表 × 網頁 欄位對照表 (Payment Mgmt)」為準。

### 2.9 Importer 的限制:正式站只換 Lib、交易內只碰 AEP 庫

用到的包:D

正式站的 Importer 上線時只換 `PBSC.C.AP.InvoiceImporter.Lib.dll`;部署資料夾裡的 `AEP.PBSC.C.AP.*` 是 2022 年的舊版,`AEP.Data.ORM.Dapper.dll` 也跟編譯用的版本 md5 不同(2026-11-09 比對)。所以:

- Lib 裡的新程式不要用到 AP 五層新增的類別或欄位。要寫新表,在 Lib 裡自己寫資料存取(比照 `Data\AEPContext.cs`)。
- 資料存取只用正式站跑過的方法:`Query`、`Query<T>`、`Execute`、`QueryFirst<T>`。不要用 `ExecuteScalar` 或其他沒用過的方法,正式站的舊版 DLL 可能沒有。
- 不要用 bulk copy:交易內用 bulk copy 又沒關連線,會升級成分散式交易(PBSCC-6591 踩過)。

建 Payable 的交易(`TransactionScope`)規則:

- 交易內只寫 AEP 庫,而且只透過繼承 `AEPDbBase` 的類別連線。同一筆連線字串在同一個交易裡開了關、再開,會取回同一條實體連線,不會升級。
- 交易內不讀 capbarbell(PBSC):那是另一筆連線字串,一進交易就升級成分散式交易。需要的 PBSC 資料在交易開始前讀好。
- 交易內不呼叫 `this.Log`:它寫本機 SQLite,等於多一條連線進交易。失敗訊息先存在變數,離開交易之後再記。
- `C_PM_` 表(例如 D 的工廠別金額)的寫入與 Payable 在同一個交易;任何一步失敗就不 Complete,整張發票回復,下一輪重試。

### 2.10 會計月份

用到的包:B(建表、寫入)、E(退稅 Summary 依會計月份歸月,只讀)

- 財務按月結帳,大胖子表按週更新;一週跨兩個月或跨年時,這週算哪個月由會計(Wendy)決定。需求出處:`D:\Claude Cowork\BQL\Payment Mgmt\From Sarah\大胖子表邏輯.xlsx` 工作表 1 第 1、2 列。
- 所以會計月份不能由程式從日期推算。2024 年大胖子表 JAN～JUN 分頁都是整週,週數依序是 4、5、4、4、5、4〔查證〕(另有少數列放在較晚的分頁)。04-27 那週 4 月佔 4 天、5 月佔 3 天,卻放在 MAY 分頁,用「多數天數落在哪個月」之類的規則推不出來〔推導〕。
- 這張表是獨立的基礎資料:不論目前有沒有功能用到都要建,日後要依會計月份查詢時直接讀它。大胖子表不做會計月份選單(參考畫面沒有,工作包 C);退稅 Summary 的出口月份用它歸月,表裡還沒有的月份暫用日曆月(工作包 E §2.8 #22)。
- 每個會計月一列,存在 `C_PM_AccountingPeriod`,**建在 CAPBARBELL**:

| 欄位 | 型別 | 說明 |
|---|---|---|
| UID | uniqueidentifier PK | |
| PeriodYear | int | 會計年。1 月可能從前一年 12 月底開始,例如 2024 年 1 月從 2023-12-30 開始 |
| PeriodMonth | int | 1～12 |
| StartDate | date | 開始日期:開始週次那一週的第一天。照現行 CAP 週次規則每週從週六開始,所以是週六 |
| EndDate | date | 結束日期:結束週次那一週的最後一天(週五)。下個月的開始日期 = 這個月的結束日期加 1 天 |
| StartYearWeekNo | char(6) | 開始週次:這個會計月的第一週,格式 yyyyww(例:2026 年 1 月是 202549),由會計(Wendy)決定 |
| EndYearWeekNo | char(6) | 結束週次:這個會計月的最後一週(例:2026 年 1 月是 202552),由會計(Wendy)決定 |
| CreatedOn / CreatedBy / ModifiedOn / ModifiedBy | | 資料腳本寫入時,`CreatedBy`、`ModifiedBy` 填提供日期的人,例如 `Wendy` |

- `(PeriodYear, PeriodMonth)` 建唯一索引 `IX_U_C_PM_AccountingPeriod_Year_Month`。
- 下列規則由 B 的資料腳本在寫入前檢查,不靠資料庫約束:StartDate 是週六、EndDate 是週五;相鄰兩個月首尾相接(後一個月的 StartDate = 前一個月的 EndDate 加 1 天),跨年也一樣;區間不重疊;兩個週次欄等於開始、結束日期用 `dbo.fn_getYearWeekNo` 算出的週次(腳本開頭 `SET DATEFIRST 7`,這個函式的結果會隨這個設定改變)。有一項不通過就整批不寫。週六到週五和 §2.5 的週次一致,所以一週不會被切到兩個月。
- 月份在查詢時套用,不寫進別的表:會計月份是 Wendy 可以調整的參數,日期改了,其他資料不用重算。查某個會計月份的 BOL:`PO_BOL.BILL_OF_LADING_DATE >= StartDate AND PO_BOL.BILL_OF_LADING_DATE < DATEADD(DAY, 1, EndDate)`(B/L Date 是 datetime,結束端用「小於隔天」)。已知週次時:`@WeekNo BETWEEN StartYearWeekNo AND EndYearWeekNo`。
- 由會計(Wendy)決定的是每個月的開始週次與結束週次,開始日期、結束日期由週次推出。維護:Wendy 每年提供 12 個月的開始與結束週次,用 B 的資料腳本寫入(工作包 B T7)。本期不做維護畫面。
- 範例資料:2024 年 1～6 月。開始、結束日期是從大胖子表 JAN～JUN 分頁的 B/L Date 推出來的:每個分頁第一個週六,到最後一個週六那週的週五。

| PeriodYear | PeriodMonth | StartDate | EndDate | StartYearWeekNo | EndYearWeekNo |
|---|---|---|---|---|---|
| 2024 | 1 | 2023-12-30 | 2024-01-26 | 202349 | 202352 |
| 2024 | 2 | 2024-01-27 | 2024-03-01 | 202401 | 202405 |
| 2024 | 3 | 2024-03-02 | 2024-03-29 | 202406 | 202409 |
| 2024 | 4 | 2024-03-30 | 2024-04-26 | 202410 | 202413 |
| 2024 | 5 | 2024-04-27 | 2024-05-31 | 202414 | 202418 |
| 2024 | 6 | 2024-06-01 | 2024-06-28 | 202419 | 202422 |

- 資料腳本目前有 16 個月:上表 2024 年 1～6 月,加上 Wendy 提供的 2025 年 7 月～2026 年 4 月。Wendy 給的 10 個月依序是 5、4、4、5、4、5、4、4、4、5 週,不是固定 4-5-4,所以不能套週數規律往後推〔查證〕。
- 2026 年大胖子表 `D:\Claude Cowork\BQL\Payment Mgmt\2026_DJCP EXPOR_NEW 20261104 1.xlsx` 的 JAN～APR 分頁,每一列的 B/L Date 都落在 Wendy 給的同一個月區間內〔查證〕,所以分頁的切法就是會計月份。
- 2024 年 7 月～2025 年 6 月、2026 年 5 月以後還沒有,等 Wendy 提供(交接摘要 §5)。沒拿到的月份不要自己往後推。
- 上線:正式站在 CAPBARBELL 建表並執行正式站版資料腳本(先只寫 2025-07～2026-04),要在 E 上線之前。
- E 的退稅 Summary「出口月份」依這張表歸月;表裡還沒有的月份暫用日曆月(工作包 E §2.8 #22)。

### 2.11 出口起算付款日(Z 欄)的算法(待定案)

用到的包:C(大胖子表的 Z)、E(退稅單的出口起算付款日、預計退稅日)

已定與未定:

- 已定:付款天數取 PBSC 的付款條件(就是 AP 用的那一份;目標是 PBSC 付款條件 = AP 付款條件)。AP 發票的到期日(Due Date)算法不改。
- 未定:大胖子表自己的規則(以 B/L Date 所在週的週六起算、再加 3 天、60 天用 56)要不要保留,等 Fizz 跟使用者確認(待確認 CheckList 第 30 項)。要保留的話,在 PBSC 取大胖子表資料的邏輯裡處理,不動 AP。

定案前,C、E 先照下面的暫定規則(Excel 現行的算法)做。C、E 用同一份計算,寫成一個類別 `PBSC.CAP.WebApi\Services\CoverSheetII\ExportPaymentDateService`(在 `D:\Source Code\WEB\PBSC.CAP.WebApi\`);由 Will 先單獨開一張小 PR 只放這個類別,Steve 合進 master 後,C、E 兩包都從 master 用,不要各寫一份(§2.12)。起算日、加幾天、天數換算各寫成類別裡的一個方法,定案後只改這個類別。

- 一張工廠發票的 Z(暫定)= B/L Date 所在 CAP 週的週六(就是 F 欄,§2.5 的兩個函式)+ 付款天數 + 3 天。
- 付款天數:取 PBSC `PO_VENDOR_RATES`(`TYPE = 'PAYMENT TERM'`、`STATUS = 1`)中,這家工廠、**工廠發票日**落在 `START_DATE`～`END_DATE` 的那一筆。這和工廠發票匯進 AP 時取付款條件的做法相同(stored procedure `CAP_GET_INVOICE_FACTORY_HEADER` 第 59～67 行〔查證:2026-11-13 讀程式〕),所以和 AP 工廠 Payable 上記的付款條件文字(例 `B/L + 60`)是同一個來源。
  - PBSCB-5739 上線時,這個 stored procedure 會改讀 `dbo.vw_VendorPaymentTerm`(條件多 `PAYMENT_TERM_UID IS NOT NULL`,並帶起算基準 `BASE_CODE`:`BOL`、`ETA`、`EOM`)。DEV 已經是新版,正式站還是讀 `PO_VENDOR_RATES`〔查證 2026-11-30:SVN 的 `D:\Source Code\~SQL\Procedure\Invoice\CAP_GET_INVOICE_FACTORY_HEADER.sql` 仍讀 `PO_VENDOR_RATES`,PBSCB-5739 還沒上線〕。所以現在照上面讀 `PO_VENDOR_RATES`;PBSCB-5739 上線時,`ExportPaymentDateService` 跟著改成讀這個 view,兩邊才會是同一個來源。改的時候 `BASE_CODE` 不是 `BOL` 的怎麼算,要另外定。
- 天數換算(暫定):條件是 60 天時用 56(整 8 週),其他天數用原數。這是 Excel「工廠付款條件」分頁的填法;PBSC 的 Cover Sheet 則是一律取整週(30 用 28、45 用 42)。
- 查不到付款條件、或 B/L Date 是空的:回空值,不要當 0 天算。畫面上顯示空白或警示。
- 多張發票合成一筆時(大胖子表的一列、退稅單的一張 BOL):各張分別算,取最晚的一天。
- 預計退稅日(T 欄)= Z + 90 天。
- E 在建退稅單當下把算好的 Z 存進退稅單,單據過了草稿就不再重算;C 每次查詢即時算。付款條件事後被改時,兩邊可能不同,T 欄跟著退稅單存的那一個。

範例:

| B/L Date | F(該週週六) | 付款條件 | 用的天數 | Z | T |
|---|---|---|---|---|---|
| 2026-05-18(週一) | 2026-05-16 | B/L + 60 | 56 | 2026-07-14(週二) | 2026-10-12 |
| 2023-12-30(週六) | 2023-12-30 | B/L + 28 | 28 | 2024-01-30(週二) | 2024-04-29 |

資料事實〔查證:2026-11-13 正式站,細節在 `D:\Claude Cowork\BQL\Payment Mgmt\docs\欄位盤點-大胖子表_20261112.md` §5.6〕:

- Excel「工廠付款條件」分頁有幾家工廠沒有跟著 PBSC 更新(JSND、ZJSS、JSSD、ZJHN、GDDZ 等),系統算出的 Z 會和 Excel 不同,以系統為準。
- AP 的付款條件主檔沒有 35、42、45、67、74 天,帶這些條件的工廠 Payable 到期日偏早(待確認 CheckList 第 29 項,Steve 另外處理)。這只影響 AB 欄(AP 的到期日),不影響 Z。

### 2.12 C、E 的開發環境:原始碼、工具、寫法守則、推送與 DEV 共用

用到的包:C、E

§2.1 的 worktree、目錄連結、MSBuild 指令、DEV 測試鎖是給在 Steve 電腦上做的 A、B、D 用的。C、E 在 Will 自己的電腦開發,以這一節為準。

原始碼從哪裡取:

- PBSC Web API:GitHub `bltwcp-cap/PBSC.CAP.WebApi`。用該 repo 的 `/new-branch` 從 `origin/master` 切 `feature/PBSCC-6712`(C)、`feature/PBSCC-6714`(E)。`ExternalDll\` 有進 git,NuGet 只用公開來源〔查證 2026-11-23〕。
- AP API(只有 C 改):SVN 的 `PBSC.CapBarbell.Web.API`(Steve 電腦上是 `D:\Source Code\WEB\PBSC.CapBarbell.Web.API\`)。
- PBSC 站台:SVN 的 `ProductionPBSC`(Steve 電腦上是 `D:\Source Code\WEB\ProductionPBSC\`)。這份 `Web.config` 的設定值是正式站的;DEV 的 PBSC 站台是 `http://192.168.1.18:8891`,PBSC Web API 的 DEV 是 `http://192.168.1.18:1234`。
- AP 站台與發票匯入程式(C、E 都不改,只當參考讀):GitHub `bltwcp-cap/PBSC.C.AP`、`bltwcp-cap/InvoiceImporter`,都是 private(Steve 電腦上是 `D:\Source Code\AEP\PBSC.C.AP\`、`D:\Source Code\AEP\InvoiceImporter\`)。工作包 C 的 AP API 讀留言時,照 AP 站台直接查 `Core_Comment` 的寫法(`PBSC.C.AP\AEP.PBSC.C.AP.DAL\Payable\PayableRepository.cs`),引用的匯入程式(例:`InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Model\InvoiceAgent\DebitMemoInvoiceAgent_Asia.cs`)在第二個 repo。沒有讀取權限時向 Steve 要。
- 前端樣本:GitHub `bltwcp/ContainerArrangement-Frontend`(舊組織)。新的前端 repo 開在 `bltwcp-cap`,由 Will 自行建立。
- 共用元件 CapMUI:用 `https://github.com/bltwcp/capMUI.git` 的 `v1` 分支當 submodule,寫法照 `bltwcp/BuyingAnalysis-Frontend` 的 `.gitmodules`(路徑 `src/capMui`)。`bltwcp-cap/capMUI` 也有 `v1`,但比 `bltwcp` 那份少 4 個 commit,沒有 BLTWCP-2572 的 token 注入,不要用〔查證 2026-11-23:兩邊 `v1` 分別是 `97989d7`、`5061484`〕。樣本 `ContainerArrangement-Frontend` 的 `src\CapMUI\` 是直接放在 repo 裡改過的版本,不照它(背景在 `D:\Claude Cowork\CAP MUI Refactoring\CAP_MUI_Project討論紀錄.md`)。

工具:

- 後端兩個方案都是 netcoreapp3.1 的 SDK-style 專案,要裝 .NET Core 3.1 SDK。建置 `dotnet build PBSC.CAP.WebApi.sln`,執行 `dotnet run --project PBSC.CAP.WebApi\PBSC.CAP.WebApi.csproj`;新檔不用加進 `.csproj`。
- 前端樣本沒有鎖 Node 版本(沒有 `.nvmrc`,`package.json` 沒有 `engines`〔查證 2026-11-23〕);Steve 的電腦是 Node v24。新 repo 用哪一版建得起來,寫進它的 `README.md`。

設定檔:

- PBSC Web API 的 `appsettings.Development.json`、`appsettings.Local.json`、`appsettings.Production.json`、`Properties\launchSettings.json` 被 `.gitignore` 排除,clone 下來沒有;repo 裡的 `appsettings.example.json` 是範本,值都是佔位字〔查證 2026-11-23〕。DEV 的連線與服務網址向 Steve 拿。這些檔不要用 `git add -f` 加回去;新增含帳密的設定時,一樣做成範本進 git、實際檔放 `.gitignore`。

後端寫法(repo 的 `CLAUDE.md` 被 `.gitignore` 排除,clone 下來沒有,重點摘在這裡):

- 分層:Controller → Service → Repository(Dapper)→ SQL Server。`PBSC.CAP.WebApi` 放 Controllers、Services、Models、Middleware;`PBSC.CAP.WebApi.Repository` 放資料存取、Entity、Model。
- 登記:業務類別的 DI 寫在 `ConfigureAndDI.cs`,框架與套件的寫在 `Startup.cs`;Repository 與 Service 用 Scoped。
- 命名:Entity 的屬性與資料表欄位名稱、數量完全相同;多表 JOIN 或只取部分欄位的用 Model。類別字尾 `Repository`、`Service`。
- 驗證:新程式一律在 action 加 `[AuthorizeToken]`(token 放在 header);`base.Result(...)` 從網址取 token,是舊寫法,不要用。目前帳號在 `HttpContext.Items` 的 `_pbsc_user_name`、`_pbsc_user_account`。
- 資料庫:連線字串鍵 `ESConnectionString`,Repository 透過 `IConnectionHelper` 取連線。Dapper 的字串預設對應成 varchar(`DbType.AnsiString`,設定在 `ConfigureAndDI.cs`),寫 nvarchar 欄位時參數要指定 `DbType.String`,否則中文會變問號。
- 例外:沒處理的例外由 `ErrorController` 統一處理;個別 Controller 只有要細部處理時才加 try-catch。
- 沒有單元測試專案。

前端寫法:

- 照樣本 repo 根目錄的 `CONTRIBUTING.md`(有進 git)。第 2 節:會呼叫 API 的按鈕一律用 `ActionButton`(點擊後冷卻 1 秒、API 進行中停用),純本地操作才用原生 `Button`;先在本地驗證、之後才經父層 callback 呼叫 API 的,也算會呼叫 API。新的 API 呼叫一律走 `useApi` / `apiCall`,不要自己 new axios。樣本 `docs\` 底下那份同名規範只在 Steve 的電腦,以 `CONTRIBUTING.md` 為準。

推送與合併:

- 可以把自己的 feature 分支推上 GitHub、開 PR 到 `master`;合併由 Steve 做。不推 `master`,已推上去的分支不改寫歷史(不 rebase、不 force push)。
- C、E 共用的 `ExportPaymentDateService`(§2.11)由 Will 單獨開一張小 PR,Steve 合進 `master` 後,`feature/PBSCC-6712`、`feature/PBSCC-6714` 再從 `master` 取得;不要合對方的分支。
- SVN(AP API、PBSC 站台):照團隊慣例,QA 測完上線後才 commit。

DEV 共用:

- 不用 §2.1 的 DEV 測試鎖(它在 Steve 的電腦上)。C 不寫 DEV 資料庫的業務資料(AEP 庫經 AP API 只讀),只有一個例外:下一條的選單與角色。測 CLAIM 說明要加、刪的留言,由 Steve 在 DEV 的 AP 畫面操作(工作包 C T6「怎麼測」第 4、5 步);E 只寫自己的八張表(§2.2)和自己建的測試資料。
- 要寫 DEV 的共用資料前先通知 Steve:WebSiteMap、`WebSiteMapRole`、角色,以及 AEP 庫或 `C_PM_AccountingPeriod` 的任何資料。

## 3. 各包負責人與一句話分工

| 包 | 內容 | 負責人 | 一句話 | 工作包 |
|---|---|---|---|---|
| A | 預付／借款(AP) | Steve | 沖銷做法 (c):Payable 加「來源預付款」欄、沖銷單自動產生、付款挑單帶出來源 Payable、作廢防護、付款傳票改掛預付科目、三張報表排除沖銷單與 Open Credit 改算、預付款一次付清,加上 F-1～F-6 前置修正;另有預付款編號、With PO 預付款、送審補明細、付款淨額防呆、部分抵用(T14～T18) | `PBSCC-6709_工作包A-預付借款資料層.md` |
| B | 會計月份表(PBSC 資料庫) | Steve | 在 CAPBARBELL 建會計月份表並用資料腳本寫入;退掉先前做好的 BOL 對照 | `PBSCC-6709_工作包B-BOL資訊導入.md` |
| C | 大胖子表(PBSC) | Will | 大胖子表做在 PBSC:A～F 欄取自 PBSC,其他欄經 AP API 取;AP API 的新端點也在這包 | `PBSCC-6709_工作包C-大胖子報表.md` |
| D | SGMV 作為付款公司(AP) | Steve | 把 SGMV 付給出口公司的出口發票與 CR／DR-EXPORT 匯進 AP、算好合同金額(單價與金額同 PBSC 合同畫面)與工廠別金額,建 SGMV 的基礎資料與科目 | `PBSCC-6709_工作包D-SGMV作為PayBy.md` |
| E | 退稅(PBSC) | Will | 退稅做在 PBSC,應退稅額用 PBSC 的工廠發票按 BOL 計算,實際退稅記在 BOL × 工廠,不取 AP 的資料 | `PBSCC-6709_工作包E-退稅功能.md` |
| F | 到票日登錄(AP) | Steve | 在 AEP 開一張表記工廠 Payable 的到票日;AP 發票清單頁(AP Invoice (Add/Edit) 頁籤)加到票日欄,勾選多張批次填同一個到票日或清除;大胖子表的 AA 讀這張表 | `PBSCC-6709_工作包F-到票日登錄.md` |

工作包都在 `D:\Claude Cowork\BQL\Payment Mgmt\docs\PBSCC-6709\`。

## 4. 相依與交付順序

- **A、B、D、F 彼此沒有程式相依,可以各自進行。** B 不再是任何包的前提。F 與 A 共用 `PayableMgmt.aspx`、`PayableMgmt.aspx.cs`,改的區塊不重疊(§5、工作包 F §2.6)。
- **A 與 D 沒有共用的 AP 檔案。** D 在 `PBSC.C.AP` 只退掉先前的程式,不改付款相關的檔案(§5)。
- **A 整包做完才能上線。** 沖銷做法 (c) 的傳票與報表都在 A 包內:只上一半時,沖銷單被拿去付款會掛到應付帳款而不是預付科目〔推導〕。
- **A 加的資料庫欄位會影響其他包。** A 合進 `PBSC.C.AP` 的整合分支後,任何包用 feature 版編出的 AP 五層讀寫 Payable 時,資料庫都要先有 `C_AP_Payable` 的「來源預付款」。所以 DEV 的 ALTER 要在 A 合併前做好;正式機的 ALTER 要在帶有 A 程式的 AP 五層 DLL 第一次部署之前執行。Importer 正式站用的是舊版 AP DLL,只換 Lib 時不受影響。
- **C 需要 D 的資料才能顯示 G、J、M 與 CLAIM 列。** 資料經 AP API 取;API 端點與 D 的先後,由 C 的負責人實作時與 Steve 討論。
- **C 的預付列查詢用到 A 加的欄位。** AP API 找預付款時,用 `C_AP_Payable` 的「來源預付款」(`SourcePayableUID`)分辨預付款與它的沖銷單(工作包 C T1、T11)。資料庫沒有這一欄時這段查詢會失敗,報表查詢跟著失敗〔推導〕。所以含預付列查詢的 AP API 要晚於 A 的 ALTER:哪個環境先有這一欄,AP API 才能部署到那個環境。
- **C 的 R～X 要等 E,AA 要等 F。** E 不取 AP 的資料,不依賴 AP API。AA 的到票日由 F 存在 AEP 的 `C_PM_PayableReceipt`,C 在 AP API 讀它(§2.8);那個環境要先建好這張表,含到票日的 AP API 才能部署。
- **上線順序:**
  - AP 這邊:A、D、F 各自可以上線,沒有先後。
  - PBSC 這邊:會計月份表(B)隨時可建;AP API 的新端點 → 大胖子表(C)。C、E 共用的 `ExportPaymentDateService` 由 Will 單獨開一張小 PR,Steve 先合進 `PBSC.CAP.WebApi` 的 master;正式站要先建好 E 的表,C 才上含退稅欄位(C 的 T7)的版本。
  - 跨兩邊:正式站的大胖子表(C)晚於 D 上線;D 的 `Export.Import.StartDate` 設在 D 上線當週,C 畫面註明出口端資料的起始日。
  - 跨兩邊:正式站要先執行 A 在 `C_AP_Payable` 加「來源預付款」的 ALTER,含預付列查詢的 AP API(C)才能上。
  - 跨兩邊:正式站要先由 F 在 AEP 建好 `C_PM_PayableReceipt`,含到票日的 AP API(C)才能上。F 可以比 C 早上線,使用者先在 AP 開始填到票日。
  - A 的 T15 會改 PBSC 站台的 `InvoicingService.cs`(With PO 預付款驗證 PO Marks),要在 A 換 AP 程式之前部署。
- **feature 只用來整合測試,上線另開分支。** 整合分支合了哪些包,在 DEV 就一起驗;上線時從 `main`(等於正式站)開 `release/<子票號>`(F 沒有子票,是 `release/PBSCC-6709-F-ReceivedDate`),只放這次要上線的那一包(用 cherry-pick 挑那包自己的 commit),編出來的 DLL 與站台才不會夾帶別包的程式。上線後把 release 分支合回 `main`,下一包的 release 分支再從新的 `main` 開;後上線的那一包把 `main` 合進自己的分支時解衝突。
  - 原因:從 feature 編出來的 AP DLL 會帶著 feature 裡所有已合併的包(例如 A 的付款改動)。
  - InvoiceImporter 除了 D,還有 PBSCC-6597、PBSCB-5773、PBSCC-5368 未上線的改動(PBSCB-5651 已暫停,不用管):誰先準備好誰先上,後上線的一方先合 `main` 再開 release。D 的 Importer 上線分支同樣從 `main` 開、只挑 D 自己的 commit;B 先前合進 feature 的程式不能帶上線(工作包 B T8 會退掉)。
  - 各包分支之後要拿別包的成果,合 `main`(已上線的),不要合 feature,免得把還沒上線的包帶進來。
- **每一包上線都要先改資料庫、再換程式。** 例如 D:正式站要先建好 `C_PM_ExportInvoiceFactory`、跑完基礎資料與科目腳本,再換 Importer 的 Lib。順序反了,出口發票寫工廠別金額會失敗、整筆回復。F 一樣:先在正式站 AEP 建 `C_PM_PayableReceipt`,再換 AP 程式。
- **權限:** 各包自己記在工作包裡,開發階段提醒上線前要設定。大胖子表與退稅做在 PBSC,會計人員要有 PBSC 的帳號與角色才用得到。

## 5. 共用檔案警示

| 檔案 | 會改的包 | 怎麼避免衝突 |
|---|---|---|
| `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Model\InvoiceAgent\ExportInvoiceAgent.cs` | (無) | D 另開新 agent,不改也不刪這個檔 |
| `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\PBSC.C.AP.InvoiceImporter.Lib.csproj` | D | 只在清單最後加 `<Compile Include>` |
| `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Properties\AssemblyInfo.cs` | (無) | 各包都不改版號,合併時由 Steve 定 |
| `InvoiceImporter\PBSC.C.AP.InvoiceImporter.Lib\Model\InvoiceAgent\AbstractInvoiceAgent.cs`、`FactoryInvoiceAgent.cs` | (無;工作包 B 的 T8 把先前的改動退掉) | 退完後要與 `main` 相同 |
| `InvoiceImporter\PBSC.C.AP.InvoiceImport.ManualVersion\Program.cs` | (無) | 這是臨時執行器;D 測試用的改動不要 commit |
| `PBSC.C.AP\APWebSite\Module\AccountsPayable\APMgmt.aspx` | A | A 只把第 520、829、1136 行的 AP 欄名公式由 `E+H+I` 改成 `H+I`。D 先前加的兩個頁籤由工作包 D 的 T5 退掉 |
| `PBSC.C.AP\APWebSite\Module\AccountsPayable\APMgmt.aspx.cs` | A | A 只改第 200 行的供應商篩選(工作包 A T8) |
| `PBSC.C.AP\APWebSite\Module\AccountsPayable\PayableMgmt.aspx`、`PayableMgmt.aspx.cs`(AP Invoice (Add/Edit) 頁籤) | A、F | 兩包改的區塊不重疊,各自的區塊見工作包 F §2.6 的表;新增的方法與指令碼不放檔尾(A 在兩個檔的檔尾都有新增)。後上線的那一包,release 分支要在先上線那包進 `main` 之後才開 |
| `PBSC.C.AP\AEP.PBSC.C.AP.Models\models\PayableComplexModel.cs` | (無) | F 另開 partial 檔 `PayableComplexModel.Receipt.cs` 加三個屬性(`ReceivedDate`、`ReceivedDateModifiedBy`、`ReceivedDateModifiedOn`),不改原檔;A 改的是基底類別 `PayableModel` |
| PBSC 站台 `App_Code\services\InvoicingService.cs`(`ProductionPBSC`、`Ext2DevSite`) | A | A 只新增一個 WebMethod(工作包 A T15),不改既有方法 |
| 付款相關:`PBSC.C.AP\APWebSite\Module\AccountsPayable\PaymentView.aspx`、`PaymentView.aspx.cs`,以及五層裡付款(Payment)的 Model、介面、BLL、DAL | A | A 改付款挑單、淨額防呆、作廢防護與付款分錄。D 不改這些檔 |
| `PBSC.C.AP` 四層 `.csproj`、`AEP.PBSC.C.AP.DI.Agent\factories\APObjectFactory.cs` | A 改 `APObjectFactory` 第 20 行(`PayableManager` 登記,T3)與第 33 行(`PaymentManager` 登記,T6);F 在 Models、InterfaceLayer、DAL、BLL、DI.Agent 五個 `.csproj` 的清單最後加行(工作包 F T1) | D 退掉先前加的三個實體後,不再改這幾個檔。F 不改 `APObjectFactory.cs`,物件工廠另開 `PayableReceiptFactory.cs`(§2.7) |
| Report 域:`IReportRepository`、`ReportRepository`、`IReportParameterize`、`IReportManager`、`ReportManager`、`ReportSearchParameters` | A | A 只改既有的帳齡、APSummary、InvoicePaid 查詢 |
| `PBSC.C.AP\AEP.PBSC.C.AP.Models\models\PayableModel.cs` | A | 其他包要改先回報 Steve |
| `PBSC.C.AP\AEP.PBSC.C.AP.BLL\Journal\JournalManager.cs` | A(`CreatePaymentByPaid`、`CreatePaymentByVoid`、`CreatePayableByVoid`) | 其他包不改 |
| `PBSC.C.AP\APWebSite\Module\AccountsPayable\PayableView.aspx`、`PayableView.aspx.cs` | A | 其他包不改 |
| `PBSC.C.AP\AEP.PBSC.C.AP.sln` | A | A 加測試專案 `AEP.PBSC.C.AP.Tests`,只新增專案,不改既有專案的設定 |
| `PBSC.C.AP\AEP.PBSC.C.AP.Tests\`(MSTest 測試專案)、`packages\MSTest.TestFramework.2.1.1\`、`packages\MSTest.TestAdapter.2.1.1\` | A 建;其他包可加測試 | A 建專案並 commit 兩個套件(版本同 InvoiceImporter 的 `Lib.Tests`)。其他包要寫 AP 的測試,放進這個專案、另開自己的檔、`.csproj` 只在清單最後加 |
| 既有的 AP API `PBSC.CapBarbell.Web.API.C.AP`(`D:\Source Code\WEB\PBSC.CapBarbell.Web.API\`) | C | 只有 C 改;A、D、F 不改。到票日由 C 在 AP API 讀 F 的表(§2.8) |
| AEP 的資料表 `C_PM_PayableReceipt` | F(建表、寫入)、C(AP API 只讀) | C 只讀有效的那一筆(`Status = 1`),從有效的 Payable 去找到票日,不從這張表反過來找 Payable(工作包 F §5) |
| `Compulsion\AEP.Compulsion\Enums\BelongToTypes.cs` | (無) | 各包都不改(§2.7) |
| `D:\Source Code\WEB\PBSC.CAP.WebApi\PBSC.CAP.WebApi\ConfigureAndDI.cs`、`Startup.cs`、`appsettings*.json` | C、E | 兩包各加自己的登記與設定鍵,只加在清單最後,前後加註解 `PBSCC-6712`、`PBSCC-6714` |
| `D:\Source Code\WEB\PBSC.CAP.WebApi\PBSC.CAP.WebApi\Services\CoverSheetII\ExportPaymentDateService`(新檔,§2.11) | C、E | Will 先單獨開一張小 PR 只放這個類別,Steve 合進 master 後,兩包都從 master 用(§2.12) |
| `D:\Source Code\WEB\ProductionPBSC\Web.config`、`Module\React\` 底下的入口頁 | C、E | 各加自己的設定鍵與自己的 `LinkTo.aspx`,不改既有的 |

各包實際會改的完整檔案清單在各自工作包的 §5。

## 6. 全案完成標準與各包的對照

全案完成:A、D 合進整合分支、整個方案能編譯、在 DEV 通過驗收條件;F 在自己的分支(從 `origin/main` 切,工作包 F §3)通過工作包 F §6 的完成標準;B 的會計月份表建在 CAPBARBELL;C、E 在 PBSC 的 DEV 通過驗收條件。

| 包 | 完成標準 | 方針的驗收條件 |
|---|---|---|
| A | 工作包 A §6 | Phase 1 討論文件 |
| B | 工作包 B §6 | 架構調整結論 §2 的 B |
| C | 工作包 C §6 | 架構調整結論 §2 的 C;Phase 3 文件 §九中與做在 AP 站台無關的部分 |
| D | 工作包 D §6 | Phase 4 文件 §五,加上架構調整結論 §2 的 D |
| E | 工作包 E §6 | 架構調整結論 §2 的 E;Phase 5 文件 §九中與做在 AP 站台無關的部分,但不含 #1 的 U～W 逐週對 Excel(E 不匯入 2024 年紀錄)與 #8 分錄(E 不產生分錄) |
| F | 工作包 F §6 | 沒有方針文件;依據是待確認 CheckList 第 11 項 |

---
<!-- 以下為附錄:修訂紀錄。交付版可自此截斷。 -->
## 附錄. 修訂紀錄

- 2026-12-09 02:56:跟著工作包 E 同時的修改(實際退稅改記在 BOL × 工廠;Steve 2026-12-09 同意照改法檔 `D:\Claude Cowork\BQL\Payment Mgmt\docs\PBSCC-6709\_待改\PBSCC-6714_工作包E改法-BOLx工廠_20261209.md` 改)。§2.2 E 的表加 `C_PM_TaxRefund_Factory`(九張);§2.8 R～X 列補一句 U～X 記在 BOL × 工廠、掛在 BOL 的補款報表先不計(Steve 2026-12-09 定,工作包 C 不改);§3 E 的一句話改成「應退稅額按 BOL 計算,實際退稅記在 BOL × 工廠」。原寫法:§2.2 E 八張表;§2.8 R～X 只寫「退稅(PBSC)」;§3 E「用 PBSC 的工廠發票按 BOL 計算」。§4、§5、§6 不改。
- 2026-12-08 23:20:工作包 F 改成在 AP Invoice (Add/Edit) 頁籤(`PayableMgmt.aspx`、`PayableMgmt.aspx.cs`)擴充,不另開到票日登錄頁 `PayableReceiptMgmt.aspx`、不在 `APMgmt.aspx` 加入口頁籤(Steve 2026-12-06 定;2026-12-08 定用 AP Invoice (Add/Edit) 頁籤,並指示交主 session 改本表)。改了抬頭範圍、§2.6、§2.8 AA 列、§3 F 列、§4 第一點;§5 `APMgmt.aspx` 一列拿掉 F,新增 `PayableMgmt.aspx(.cs)`(A、F 共用)與 `PayableComplexModel.cs`(F 另開 partial 檔,不改原檔)兩列。原寫法:F 在 `APMgmt.aspx` 的 `MainTabPanel` `</Items>`(第 1379 行)之前加入口頁籤通到新頁(工作包 F 原 T4),F 與 A 只共用 `APMgmt.aspx`。
- 2026-12-02 14:23:唯一索引的名稱前綴由 `UX_` 改成 `IX_U_`,照公司的 .NET 撰寫規範(Steve 2026-12-02 定,Payment Mgmt 範圍全部一起改;原本的 `UX_` 是寫文件時自己取的,沒有依據;Will 在 PBSCC-6714 T1、T2 的提問指出)。本檔改的是§2.10 的 `IX_U_C_PM_AccountingPeriod_Year_Month`。工作包 B、D、E、F 的唯一索引同時改名。
- 2026-12-01 15:36:工作包 F 的票號、分支、頁籤時機改成定案內容(Steve 2026-11-25～12-01 在 F 的討論中定,2026-12-01 同意改本表)。F 不另開子票、用主票 PBSCC-6709;分支 `PBSCC-6709-F-ReceivedDate`(原寫 `feature/<子票號>`)、上線分支 `release/PBSCC-6709-F-ReceivedDate`;資料夾開工時才建(原寫「子票開出後才建」);`APMgmt.aspx` 的入口頁籤(工作包 F T4)等 Steve 通知準備打包整合測試時才加(原寫「F 動手前先回報 Steve」)。改了抬頭的票號與範圍、§2.1(F 的資料夾一列、commit 訊息與註解格式補 F 的寫法)、§2.6、§4(上線分支補 F 的名稱)、§5 `APMgmt.aspx` 一列。工作包 C 讀的內容沒有變。

- 2026-11-30 10:48:§2.11「付款天數」補一點:PBSCB-5739 上線時 `CAP_GET_INVOICE_FACTORY_HEADER` 會改讀 `vw_VendorPaymentTerm`,`ExportPaymentDateService` 要跟著改;現在照原寫法讀 `PO_VENDOR_RATES`。起因是 Will 2026-11-26 在 DEV 看到這支 SP 已經是新版(DEV 有 PBSCB-5739 還沒上線的修改)。Steve 2026-11-30 同意(Will 的回報在 `D:\JIRA\【PBSCC-6712】Payment Mgmt - 大胖子報表功能\Others\20261126_T6_CLAIM配對與Z付款條件來源\`)。
- 2026-11-25 18:28:§2.12「原始碼從哪裡取」的 DEV PBSC 站台位址由 `http://192.168.1.18:8088` 改成 `http://192.168.1.18:8891`。原寫的 8088 是 AP 站台〔查證 2026-11-25:8088 的登入頁標題是「YAEP - Login」,8891 是「Capbarbell.com : Login」〕。Steve 2026-11-25 同意改;跟著工作包 C 同一時間的修改。
- 2026-11-25 11:49:§2.12「DEV 共用」第一點,C 寫 DEV 資料的例外由兩個改成一個:測 CLAIM 說明時加、刪留言改由 Steve 在 DEV 的 AP 畫面操作,C 的負責人不用進 AP 站台(Steve 2026-11-25 同意;跟著工作包 C 同一時間的修改)。
- 2026-11-25 11:45:§2.8 最後一點,「API 的端點規格由 C 的負責人實作時與 Steve 討論」改成「由 C 的負責人自行決定(工作包 C §4 開頭)」。Steve 2026-11-25 已定 API 開發只定方向、具體做法由負責人決定,工作包 C 在 10:06 改了,這裡漏改(Will 讀完文件後指出;Steve 2026-11-25 同意:「兩處文件漏改由 Claude 改」)。
- 2026-11-25 09:49:§2.12 原始碼位置那一點,工作包 C 讀留言的參考由「照 AP 站台的寫法呼叫留言服務(`APWebSite\App_Code\Comment\`、`App_Code\Config.cs`)」改成「照 AP 站台直接查 `Core_Comment` 的寫法(`AEP.PBSC.C.AP.DAL\Payable\PayableRepository.cs`)」。起因:盤點現有端點時讀到留言存在 AEP 的 `Core_Comment` 表,工作包 C T1 同時改成直接查表(Steve 2026-11-25:「由 Claude 更新兩份」)。
- 2026-11-25 09:01:交付工作包 C 前的全面檢查,Steve 2026-11-25 同意:照建議全部改。
  - 加入工作包 F(AP 到票日登錄,Steve 負責,子票還沒開、先用主票)。起因是待確認 CheckList 第 11 項:Steve 2026-11-24 定到票日改存 AP 工廠發票層、AP 端另開工作包、退稅(E)的到票日整個拿掉。改了抬頭(票號、分支、範圍、工作包份數)、§1(加待確認 CheckList)、§2.1(用到的包、F 的資料夾一列、DEV 部署前先確認)、§2.2(`C_PM_PayableReceipt`)、§2.6(F 的入口頁籤)、§2.7(F 新增實體、另開物件工廠)、§2.8(原「R～X、AA｜退稅｜E」拆成 R～X 歸 E、AA 歸 F 與 C)、§3、§4、§5(`APMgmt.aspx`、四層 `.csproj`、AP API 三列,新增 `C_PM_PayableReceipt` 一列)、§6。工作包 E 文件內的到票日欄位與退稅狀態 200 還沒改,等退稅那邊的清單,本表沒有描述它們。
  - §4 補兩條上線順序:含預付列查詢的 AP API 要晚於 A 的 `C_AP_Payable` ALTER(查詢用到 `SourcePayableUID`,原本只寫 AP 五層 DLL 的部署要晚於 ALTER,沒寫到 AP API);含到票日的 AP API 要晚於 F 建表。
  - §2.8 已定案的欄位照定案寫(待確認 CheckList 第 13、15、26 項,Steve 2026-11-24 定):K 這一期不做、留空白(原寫「待使用者確認」「未定」);M 不另外加天數;AB 取最晚到期日、AC 全部付清才顯示最晚付款日。N 的「同一筆匯款」由「用 M」改成「出口公司 + M」,和工作包 C §2.5 一致。
  - `ExportPaymentDateService` 由誰建:§2.11 與 §5 原寫「哪一包先做到就由那一包建」,和 §2.12、§4 的「Will 先開小 PR、Steve 合進 master」不同,統一成後者。
  - §2.12:原始碼位置補 AP 站台 `PBSC.C.AP` 與 `InvoiceImporter`(工作包 C 的留言服務與匯入程式引用要讀);DEV 共用那一條的「六張表」改八張,「C 在 DEV 只讀」補上兩個例外(AP 留言、選單與角色)。
  - §4「A 的 T15 … With PO 預付款查 CAP#」改成驗證 PO Marks(工作包 A T15 第 6 步 2026-11-24 已改用 PO Marks)。
  - §5 表格中間的空行拿掉(空行把表格切成兩段,後三列顯示不成表格)。
  - 09:03 核對時修正:§6「全案完成」原先把 F 寫成合進整合分支;工作包 F §3 的分支是從 `origin/main` 切、不經整合分支,改成 F 在自己的分支通過工作包 F §6。
- 2026-11-24 14:44:§2.2 E 的表加 `C_PM_TaxRefund_Supplement`(退稅少收後稅局補退的補款;工作包 E 同日新增 T10,待確認 CheckList 第 9 項,Steve 2026-11-24 同意照改法清單改)。
- 2026-11-24 14:18:§2.2 E 的表加 `C_PM_TaxRefund_DeclFormat`(申報表格式對照;工作包 E 同日改成支援寧波、天津兩種申報表格式,Steve 2026-11-24 同意)。
- 2026-11-24 11:41:§2.12 兩處(Steve 2026-11-24 定):DEV 的 PBSC 站台與 PBSC Web API 位址直接寫明(原寫「開工前向 Steve 拿」);C、E 新的前端 repo 由 Will 自行建立(原寫「空 repo 由 Steve 建」)。
- 2026-11-23 15:56:C、E 交給 Will 在自己的電腦開發前的盤點,新增 §2.12(原始碼位置、CapMUI 用 `bltwcp/capMUI` 的 `v1`、.NET Core 3.1 與 Node、設定檔範本、WebApi `CLAUDE.md` 的重點、前端 `CONTRIBUTING.md`、推送與 PR、DEV 測試鎖不適用)。§2.1 寫明 C、E 只適用「資料庫與執行」;§1 技術筆記註明是舊架構;§4 `ExportPaymentDateService` 寫明由 Will 開 PR、Steve 合併(兩包同一人,原寫法讀起來像由別人建)。Steve 2026-11-23 同意改。
- 2026-11-18 11:23:§2.10 四個欄位改用 Steve 2026-11-18 定的中文名稱與說明(開始日期、結束日期、開始週次、結束週次;口語用「開始／結束」,不用「起／迄」),並寫明會計決定的是週次、日期由週次推出;寫入檢查留在寫入規則段。B 包提出,Table Schema 試算表已同步。
- 2026-11-18 11:02:§2.10 會計月份表加 `StartYearWeekNo`、`EndYearWeekNo` 兩欄(Steve 2026-11-18 同意,B 包提出;建表與兩支資料腳本已改,DEV 已重建並寫入 16 列):欄位表、寫入檢查、用週次查的寫法、範例表跟著改。順帶修正同節兩句過時:E 已改用會計月份歸月(CheckList 第 58 項),上線要在 E 之前。
- 2026-11-18 10:50:§2.10 用到的包補 E:工作包 E 改寫後,退稅 Summary 的出口月份依會計月份歸月(待確認 CheckList 第 58 項)。
- 2026-11-18 10:20：大胖子表的程式命名由 `PaymentSheet` 改成 `CoverSheetII`（Steve 2026-11-18，待確認 CheckList 第 50 項），§5 共用檔案的路徑跟著改。
- 2026-11-18 10:10:更正今天修訂紀錄的時間。09:45 實為 09:00、10:30 實為 09:06、11:55 實為 09:51(原本寫的是估計值,不是實際修改時間;以 git commit 時間為準)。內容沒有改。
- 2026-11-18 09:51:Steve 2026-11-18 對待確認 CheckList 定案,同步本表。§2.1 刪表不用問 Will 的例外加上 D 的 T2(第 49 項)。§2.7 BelongToTypes 由 Steve 還原(第 41 項)。§2.8 預付列這一期列入(第 32 項,Steve 原話「列入」),做法在工作包 C T11。§4:`ExportPaymentDateService` 先開小 PR、E 的表先建 C 才上 T7(第 53 項);C 晚於 D 上線(第 46 項);PBSCB-5651 已暫停(第 36 項,Steve 原話「這已經 suspend 不用理會」);A 的 T15 要先部署 PBSC `InvoicingService.cs`(第 37 項)。§2.6、§5 `APMgmt.aspx.cs` 改由 A 改第 200 行(第 35 項),新增 PBSC `InvoicingService.cs` 一列。
- 2026-11-18 09:06:§2.8 A～F 那一列,E 欄原寫「取法還沒定」,待確認 CheckList 第 25 項 2026-11-16 已查證定案,改指工作包 C T5。
- 2026-11-18 09:00:依全面覆盤照事實修正,另把已列入待確認 CheckList 的項目改指題號。抬頭補 C、E 在 `PBSC.CAP.WebApi` 的分支,`PBSC.C.AP` 的 `PBSCC-6712`、`PBSCC-6714` 已不使用。§2.1:「不 push(沒有遠端)」和同節「兩個 repo 都在 GitHub」矛盾,改成不自行 push;「合整合分支」和 §4「合 main」矛盾,改成上線成果合 `main`、整合測試才合整合分支;刪 DEV `C_PM_` 表先問 Will 補 B 的 T8 例外(Steve 2026-11-17 在 B 包);補 DEV 測試鎖規則的引用(工作包 A §2.5 已在用)。§2.4 寫出 `ExportClaim`。§2.7 `BelongToTypes` 改指第 41 項。§2.8 Y 照第 21 項定案寫狀態條件;預付列改指第 32 項。§2.10 會計月份選單改「C 不做」(Steve 2026-11-16 同意 C 的改版)。§3 A 補 T14～T18 與一次付清。§4 InvoiceImporter 原寫「只有 D 會改」,實際還有四張票的未上線改動,改指第 36 項。§5 `APObjectFactory` 補 T6 改的第 33 行。§6 E 的驗收排除 Phase 5 §九 #1 的 U～W 與 #8 分錄。
- 2026-11-17 16:05:依工作包 D 同日的改版同步(Steve 2026-11-17 定四件事,細節與原寫法在工作包 D 附錄)。§2.2 D 的表只剩 `C_PM_ExportInvoiceFactory`(拿掉 `C_PM_ExportInvoiceExt`:G、J 與 Payable 重複,AG 不實作,H、I、K、L 這一期不取);§2.8 的「G、J、AG 與工廠別的 G」一列拆成三列:G、J 讀 Payable,工廠別的 G 讀工廠別金額表,AG 不實作(欄位盤點已定,原本這裡還寫來源是 D 的兩張表);G 的算法改以 PBSC 合同畫面為準,免費樣品與 `PDRF` 列沿用 AP 的 Free 機制不計入,樣品單照常建;§2.9、§3、§4 提到延伸表、兩張表的句子跟著改。改版前的全文:`D:\Claude Cowork\BQL\Payment Mgmt\docs\PBSCC-6709\_改版前_20261117\PBSCC-6709_分工總表.md`。
- 2026-11-17 14:42:§2.2 E 的表拿掉 `C_PM_TaxRefund_Entry`(Steve 2026-11-17 決定工作包 E 移除 T10 分錄紀錄與會計輸出,E 只做退稅登錄與追蹤)。
- 2026-11-17 11:45:§2.11 標為待定案(Steve 2026-11-17:Z 嚴格來說要等 Fizz 跟使用者確認才定案)。已定的只有兩件:付款天數取 PBSC 的付款條件(PBSC = AP)、AP Due Date 不改;大胖子表自己的規則(週六起算、+3、60 用 56)要不要保留待 CheckList 第 30 項,保留的話在 PBSC 取資料時處理。原寫「Z 照 Excel 原本的邏輯在 PBSC 算,不對到 AP 的到期日」與「只有天數換算是預設」;§2.8 的 Z 列同步。
- 2026-11-16 17:21:AD 這一期不取資料(Steve 2026-11-16 依 Fizz 會議紀錄第 90 行,待確認 CheckList 第 12 項),工作包 D 拿掉付款手續費欄位:§2.1 commit 範例、§2.2 例外只剩 A、§2.7 D 不改付款、§2.8 AD 列、§3 D 的一句話、§4 欄位與上線順序拿掉手續費。§5 付款相關檔案與 `JournalManager.cs` 兩列另外調整。
- 2026-11-16 11:19:工作包 C、E 已照架構調整結論整份改版(Steve 2026-11-16 同意改法),本表同步:抬頭「C、E 尚未改版」改寫;§2.1 的 C、E 兩列改成不使用 `D:\WT\PBSCB-XXXX\`;§2.2 E 的快照表改名 `C_PM_TaxRefund_Invoice`;§2.8 的 Z 指向新節;新增 §2.11 出口起算付款日的算法(C、E 共用;天數換算是預設,待確認 CheckList 第 27、30 項);§3、§6 拿掉「待改版」;§5 補 C、E 在 PBSC 這邊共用的檔案。
- 2026-11-16 08:44:§2.8 照 2026-11-13 大胖子表欄位 10 點討論的結論同步(Steve 定案,細節在 `D:\Claude Cowork\BQL\Payment Mgmt\docs\欄位盤點-大胖子表_20261112.md` §1):Y 定為 AP 工廠 Payable 金額(原寫「來源還在討論」);N 改用 PBSC 參數、每筆匯款記一次(原寫「SGMV 付款的手續費,D 提供」);H、I、L、P、Q 這一期不取資料(原寫 H 由 D 提供、I／L／P／Q 人工輸入);K 待使用者確認;E 改成要做,只在轉艙列顯示;補 C 欄多張 PO 的合併寫法。
- 2026-11-13 15:25:`PBSC.C.AP`、`InvoiceImporter` 於 2026-11-13 推上 GitHub(組織 `bltwcp-cap`,private),commit 編號全部換新;`PBSC.C.AP` 的分支改成正式票號(`feature/PBSCC-6709`、`PBSCC-6710`、`PBSCC-6712`、`PBSCC-6713`、`PBSCC-6714`),`InvoiceImporter` 的分支名沒改。本文的 commit 編號與分支名已換成新的;本附錄較早的紀錄保留當時的寫法,其中的編號是改寫前的。對照:`PBSC.C.AP` 見 `D:\Backup\PBSC.C.AP_GitHub前_20261113\commit_map.tsv`;`InvoiceImporter` 的舊 commit 用本機 tag `backup/pre-github-20261113/<分支名>` 找。§2.1 補上 GitHub 的版控規則;B 包的 `PBSC.C.AP` 改寫成實際狀態(停在基線、沒有分支)。
- 2026-11-13 10:39:會計窗口由 Wanyi 改為 Wendy(Wanyi 已離職,Steve 2026-11-13 告知)。本文提到 Wanyi 的地方都改成 Wendy,包括「先前提供 2025 年 7 月～2026 年 4 月起訖日」的敘述;那批日期實際是 Wanyi 在職時提供的。附錄的舊紀錄不改。
- 2026-11-13 10:04:依架構調整(Steve 2026-11-12 定案、2026-11-13 指示動手改 A、B、D)改寫。大胖子表(C)與退稅(E)改做在 PBSC;AP 不存 BOL 屬性、不建 BOL 對照表,改用匯入歷史;AP 的資料經既有的 AP API 取。改動:
  - 抬頭:母方針加「架構調整結論」並定為優先;範圍改寫;加「C、E 尚未改版」的說明。
  - §2.1:B 的資料夾標為 T8 後不再使用;C、E 兩列標待改版;拿掉 E 的第三方套件例外與 `PM_BOL` 的說明;加「動 DEV 前先跟 Will 確認」。
  - §2.2:「不改 `C_AP_*`」加 D 在 `C_AP_Payment` 加手續費欄位的例外;各包的表改成 B 一張(CAPBARBELL)、D 兩張(原四張,`C_PM_FXReceipt`、`C_PM_PayableExt` 取消)、E 改建在 CAPBARBELL。
  - §2.3:原「BOL 主檔與 BOL 對照表」(`C_PM_BOL`、`C_PM_BOL_Payable` 的欄位、一張 Payable 對多張 BOL、C 與 E 納入 Payable 狀態不同)整節換成「用 AP 的匯入歷史」。
  - §2.4:原「寫入 BOL 對照的共用函式」(`WriteBOLMapping` 的簽章與呼叫端責任)取消,保留節號;交易規則搬到 §2.9。
  - §2.5:原本「週次在 BOL 寫入時算好存成 `WeekYear`、`WeekNo`,實作在 B 的 `BOLWeekCalculator`」改成直接用 PBSC 的函式。
  - §2.6:原本 C 的按鈕、D 的收匯頁籤、E 的退稅頁籤在 `APMgmt.aspx` 的插入位置約定作廢。
  - §2.7:原本 D、E 各自新增實體的登記規則,改成 A、D 都不新增實體;C 在 Report 域檔尾新增查詢的約定作廢。
  - §2.8:原本「資料由誰提供、誰接進報表、什麼時候接」的表,換成各欄來源表。AB 由「D 的擴充表人工輸入」改為 AP 到期日;AD、N 改為付款上的手續費;M 改為 SGMV 付款的付款日;O 改為報表算。
  - §2.9:加上原 §2.4 的交易規則。
  - §2.10:表改建在 CAPBARBELL;拿掉「查詢時對 `C_PM_BOL.BillOfLadingDate`」與「C 上線前要先建表、選單會是空的」;加「獨立的基礎資料」。
  - §3:B、C、D、E 的一句話。
  - §4:原「B 最先合併;合併順序 B → E,之後 C、D 沒有先後;上線順序 B → D → A、E、C(2026-11-11)」作廢,改成 A、B、D 各自進行,AP 與 PBSC 兩邊各自的順序。
  - §5:拿掉 B 會改的檔與 C、E 在 AP 會改的檔(WebAPI 專案、React 報表站、`Web_appsetting.config`、`ExcelDataReader`、TestConsole);加付款相關檔案由 A、D 共用。
  - §6:全案完成的定義。
  - 以下是改寫前的紀錄,其中的節號與內容指改寫前的版本。
- 2026-11-11 13:41:§4 上線順序改成 B → D → A、E、C(Steve 決定,A 的 QA 較久),新增「feature 只用來整合測試、上線從 main 開 release/<子票號>」規則;原本「上線順序預設與合併順序相同」一句作廢。D 的 PBSC.C.AP 上線分支 release/PBSCC-6713 由 D 包建立並驗證中。
- 2026-11-11 11:13:§2.3 `C_PM_BOL` 拿掉 `CustBolNo`(Steve 指示;C、D、E 都沒有讀它;B 包 commit 6a956bc)。
- 2026-11-11 09:44:開票(主票 PBSCC-6709,子票 6710～6715)。資料夾與檔名由 PBSCB-XXXX 改成 PBSCC-6709;抬頭的票號說明、§2.1 commit 訊息與程式註解格式、§2.6 頁籤標記改用子票號。worktree 路徑、分支名、開票前的 commit 照舊。
- 2026-11-10 18:36:Steve 決定報表 G～Q、AB、AD、AG 與 GP 改由 C 接:C 是下游,直接讀 D 的表,不另建 view。原本 2026-11-09 的分工是 D 在 C 合併後改 C 新增的查詢、WebAPI 與畫面(工作包 D 原 T10),所以 D 要等 C 合併、合併順序 C 在 D 前。改:§2.8 開頭、表格與 GP 那條;§3 C、D 的一句話;§4 相依與合併順序(B → E,之後 C、D 沒有先後);§5 Report 域與 WebAPI／React 兩列。工作包 D 的 T10 刪除,內容搬到工作包 C 新增的 T11。
- 2026-11-10 13:53:§2.10 現況更新。原文「2024 年 7 月以後還沒有、DEV 只放 6 列」已過時:Steve 2026-11-10 轉交 Wanyi 的 2025-07～2026-04,10:43 已寫入 DEV(共 16 列)。另記 Steve 2026-11-10 放入的 2026 年大胖子表 JAN～APR 分頁與 Wanyi 的日期一致;4-5-4 一題由 Wanyi 給的週數直接回答(不是固定)。
- 2026-11-10 10:24:Steve 決定 A 包的測試改成新建 MSTest 測試專案(不借用 TestConsole):§5 TestConsole 那列改回只有 E;`.sln` 那列改成 A、C 都會加專案;新增測試專案與 MSTest 2.1.1 套件一列。10:21 那筆改動作廢。
- 2026-11-10 10:21:§5 TestConsole 那列由「E」改為「A、E」:A 包 T14～T18 的 BLL 測試原本只在 scratchpad,主 session 判斷要留在 repo 供整合與上線前回歸,借用 TestConsole,寫法比照工作包 E T1 第 10 步(另開新檔、`Main` 開頭依子命令分派)。
- 2026-11-09 17:23:新增 §2.10 會計月份(Steve 2026-11-09 決定納入本期,用對照表)。需求出處是 Sarah 的「大胖子表邏輯.xlsx」:財務按月結帳,一週跨月或跨年時由 Wanyi 設定截止日。原本 Phase 5 文件 §七把「週跨月的截止日參數」列為不在本期、等週次規則定了再做;週次規則已定,改由 B 建 `C_PM_AccountingPeriod` 與資料腳本(工作包 B T7)、C 在報表加會計月份選單(工作包 C T10)。連帶改 §2.2 B 的表、§2.5 第 1 條、§3 B 的一句話。
- 2026-11-09 16:49:§2.5 週次規則改成集團(CAP)週次(Steve 說明:每年 2/1 所在那週為該西元年第 1 週、每週週六起週五止,與 `dbo.fn_getYearWeekNo` 相同),取代初版預設規則(週日起、週六止、週六最接近 1/1)。連帶改 §2.3 範例(2023-12-30 的 BOL 週次由 2024/1 改 2023/49)與 §3 B 包說明(回補範圍改以 B/L Date 2023-12-30 起)。B 包已改程式、DEV 已重算。C 工作包的週次相關段落尚未改。
- 2026-11-09 16:35:§2.3 第 114 行「一張 Payable 對到多張 BOL」補上 B 包在 DEV 的實查結果(0 筆,只涵蓋 DEV)與 Steve 的判斷(正式站也不預期出現,回補後以 `T6_對帳.sql` 第 6 段確認);原寫「實際筆數由 B 包回補時在 DEV 量」「怎麼分攤等 B 量完後由 Steve 定」已過時。C、E 的標示規則不變。
- 2026-11-09 15:11:§2.2 刪掉「純關聯的對照表例外」,改成每張新表都要有 UID 與四個建立修改欄位(Steve 2026-11-09 於 B 包裁定:團隊規則,對照表也不例外);§2.3 `C_PM_BOL_Payable` 改成主鍵 `UID`、`(BOLUID, PayableUID)` 唯一索引,補四個建立修改欄位(B 包 commit 5c1c28e,DEV 已改結構)。原寫法:主鍵 `(BOLUID, PayableUID)`、只有 `CreatedOn`。
- 2026-11-09 10:56:依工作包 A 改版(沖銷做法 (c))補 §5 `APMgmt.aspx` 一列;依工作包 C、E 的回報在 §2.3 標出兩包納入 Payable 狀態的差異。
- 2026-11-09 10:55:依工作包 D 回報:§2.2 補 `C_PM_ExportInvoiceFactory`、`C_PM_PayableExt`;§2.6 頁籤插入點更正為第 1379 行 `</Items>` 之前;新增 §2.9 Importer 正式站的相依限制(原本 B、D 工作包各寫一份)。
- 2026-11-09 10:45:Phase 1 沖銷做法 (c) 定案(Steve,Phase 1 session 轉達),A 包加入傳票與三張報表;A 又會改 Report 域既有查詢,§2.7、§5 一併更新。E 包表名與獨有共用檔補進 §2.2、§5,Bin 新增第三方 DLL 要 commit 列為 §2.1 例外。抬頭先前寫的 10:45、10:55 比實際快,已更正為實際時間。
- 2026-11-09 10:41:GP(AE、AF)改由 D 在最後的接線 Todo 計算(工作包 C 回報:C 合併時還沒有 G、N)。
- 2026-11-09 10:37:依工作包 A、C 的讀碼結果修正。§2.8 改成「誰提供、誰接線」:G～Q、AB、AD、AG 歸 D(G～Q 由 Steve 接是已確認的分工,初版誤歸 C);AA 改用 E 的紙本到票日,不照 Phase 3 待決 #6 另建 Payable 擴充表,AB、AD 的擴充表由 D 建。§4 合併順序改 B → E → C → D,A 合併可提前、上線等沖銷做法定案,並補 A 加欄位的部署規則。§5 依 A、C 實際會改的檔案重列;C 的設定檔是 `Web_appsetting.config` 不是 `Web.config`。
- 2026-11-09 10:30:依工作包 B 的讀碼結果修正 §2.2(對照表主鍵例外)、§2.3(一張 Payable 可能對多張 BOL)、§2.4(呼叫端責任)、§4(先建表再換程式)、§5(補三個共用檔)。抬頭原寫 11:30 是誤植。
- 2026-11-09:初版。Steve 決定 Payment Mgmt 拆五包、各在 git worktree 並行,暫用票號 PBSCB-XXXX。出口發票的 BOL 對照原本在 Phase 2 文件預設「B 一併加」,為避免 B、D 同改 `ExportInvoiceAgent.cs`,改由 D 負責。
