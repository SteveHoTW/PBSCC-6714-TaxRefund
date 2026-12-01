# Payment Mgmt — Phase 5：退稅功能（實作細節）

> **本檔為工作主版（master）**，未定稿期間持續修改。上位文件：Google 文件「Payment Mgmt — 方案C 設計基礎與 AP 現況盤點」（https://docs.google.com/document/d/1hXx-972Kvm21iupjQsZlR2alAhfYXTx48d5XwyJdRpU/edit，2026-11-06 起為唯一版本）；BOL 相關前置：`Phase2_BOL資訊導入_實作細節.md`。

**用途：** Phase 5「退稅功能」的資料模型、頁籤、申報流程、備查文件、月結凍結與報表欄位定義，供實作計畫使用。
**範圍：** CheckList 已定的 7 項：會計三題回覆（設計前提）、退稅資料模型、退稅頁籤與申報流程、備查文件管理、報表 R–X／GP／GP% 欄位定義、月結凍結、驗收；另含三個條件項（會計回覆後才確定）。
**不在本期：** BOL 主檔與對照表的建立（Phase 2）、報表站與欄位接線（Phase 3）、出口發票匯入修復與 SGMV 反向付款（Phase 4）、預付／借款列（Phase 1）。
**負責人：** Will
**最後更新：** 2026-11-09（#20 報關單號欄位確認、Dev 抽查結果、§2.7 老闆原則對照、§2.8 與 §5.2 Search 頁三層）

**查證標記：** ✅ = 已在原始碼或原始資料（Excel、Google 試算表）實地查證；◻ = 本文提案，待裁定；⛔ = 前置卡點，未解開前對應段落不能定案。由查證事實推算、但未直接驗證的句子，文內以「推算」「未直接驗證」字樣標明。
**程式位置寫法：** 方法名為主、行號為輔；行號基準為 2026-11-06 本機工作副本（`D:\Source Code\AEP\PBSC.C.AP`、`D:\Source Code\AEP\InvoiceImporter`）。

---

## 一、本期要解決的問題

✅ 現況三件事同時成立，構成本期的必要性：

- **AP 沒有退稅的任何實體。** 方案C §二 已查：全 repo 找 refund / receivable / revenue / tax rebate 零命中。本次在 `InvoiceImporter` 以 `grep -rni "TAX_RATE|REBATE|REFUND|TAXRATE|VAT" --include=*.cs` 再查一次，命中的只有 `GetResult`、`private`、`RefactoryProcess` 這類字串片段，沒有任何退稅或稅率欄位。
- **退稅的所有欄位現在都在 Excel 大胖子表 R～X 欄，靠公式與人工輸入維持**（欄位定義見 §二-1）。退稅率、1.13 分母、+90 天這三個參數都寫死在公式裡，一改公式整張表的歷史列都會跟著變。
- **申報是「以提單為單位、分批、拖長」的作業。** 大胖子表 `2015-2024` 工作表每個月份有「第一次申報金額」到「第九次申報金額」九個欄位，另有「已出口申報待退／已出口已申報／已出口未申報」三個狀態欄 ✅；從 B/L Date 到實際退稅日可橫跨數月（交接摘要 §6.5，推算值）。這表示「申報批次」與「狀態」都是真實存在的作業實體，不是報表欄位而已。

**本期目標：** 在 AP 系統內新增獨立的退稅頁籤與自有資料表，讓每張提單（BOL）有一張退稅單，應退稅額等衍生數值在建單時算好並落地，申報與入帳沿狀態流進行，備查文件掛在同一張單上，報表 R～X 欄直接從這裡取值。

---

## 二、現況與資料來源

### 2.1 大胖子表 R～X 與 GP 欄的定義

✅ 來源：Google 試算表「大胖子表 × 網頁 欄位對照表」（`欄位對照` 頁籤 A1:L38）＋ Excel `From Sarah\2024_NBCP EXPOR_NEW 20240717(大胖子表).xlsx` JAN 工作表第 2 列標題與第 10～34 列公式。兩者一致。

| Excel 欄 | 欄名 | 性質 | 公式／來源 | 系統落點（本期） |
|---|---|---|---|---|
| R | 退稅率 | 人工（多為 0.13） | 邏輯檔第 15 列寫「PBSC 參數（Payment term / TAX）」 | 退稅單 `TaxRate`（建單落地） |
| S | 应退税额 | 公式 | `=IF(R="","",ROUND(Y/1.13*R,2))` | 退稅單 `RefundAmountExpected`（建單落地） |
| T | 预计退税日期 | 公式 | `=Z+90` | 退稅單 `ExpectedRefundDate`（建單落地） |
| U | 退税申報日期 | 人工日期 | 同一 CAP# 各工廠列相同 | 退稅單 `DeclarationDate`／申報批次 |
| V | 實際退稅日期 | 人工日期 | 邏輯檔第 16 列指定人工輸入 | 退稅單 `ActualRefundDate` |
| W | 實際退税额 | 人工（常為加總算式） | | 退稅單 `ActualRefundAmount` |
| X | 退稅差異 | 公式＋文字備註混用 | `=IF(W="","",W-S)` | 退稅單 `DifferenceAmount`；文字備註拆到 `Remark` |
| Y | 支付工厂货款 | 公式±人工調整 | `=ROUND(G/1.01/(1.13-R)*1.13,2)` | AP `C_AP_Payable.Amount`（經 Phase 2 對照表加總）；退稅單另存快照 `FactoryAmount` |
| Z | 出口起算付款日 | 公式 | `F + VLOOKUP(工廠付款條件天數) + 3` | 退稅單 `PaymentDueDate`（建單落地；公式待確認，見 §四-4） |
| AE | GP ¥ | 公式 | `=G-N+S-Y` | Phase 3 計算；本期只供應 S |
| AF | HKKW GP % 驗算 | 公式 | `=IF(B="HKTYH" 或 "SGMV", AE/G, "")` | Phase 3 計算 |

✅ 從 Excel 樣本列觀察到、與設計直接相關的事實：

- **U／V 以 CAP# 為單位一致。** JAN 第 10～14 列（CA36-011，JSCB／JSND／JSRX／JSSF／ZJHS 五家工廠）U 都是 2024-03-13、V 都是 2024-03-15；第 15～23 列（CA36-012-1，九列）U 都是 2024-02-08、V 都是 2024-02-09。對應 Sarah 的規則「以 BOL 為單位申報」。
- **S 是逐列（CAP# × 工廠）四捨五入**，不是整票加總後才四捨五入。這決定 §四-4 的計算層級問題。
- **Y 常有人工尾差調整。** 第 16 列 `…+0.03`、第 17 列 `+0.01`、第 24 列 `-0.01`、第 21 列直接改寫成 `=ROUND(648*69.9646*1.13,2)`。驗收比對時要以 AP 的 Payable 金額為準，不複製 Excel 的手調。
- **Z 會查不到值。** 第 22 列（TJ33-087）Z 與 T 都是 `#N/A`，因為該工廠代碼不在 `工廠付款條件` 頁籤裡。系統端不能用 0 天默默帶過，要有「無法推算」的狀態。
- **預付／借款列沒有退稅欄位。** JAN 第 3～9 列（A 欄為「借款」「预付」）只有 Y（金額）與 Z，R～X 全空。預付列不產生退稅單。
- **X 欄的文字備註很少。** JAN～JUL 七個工作表掃一遍（第 24 欄非公式的字串），只有 JUL 第 18 列一筆 `WMT内销库存`。這一筆就是「整筆不退稅轉內銷」的實例，狀態流要能表達。
- **工廠付款條件會隨時間改。** `工廠付款條件` 頁籤 G 欄／`Sheet1` D 欄有「2021/7/30 开始 B/L+28」「ETD 9/22 這周開始付款期改成 BL+28 天」「HBTX 工厂从新订单开始改为 BL+21 天」等逐版註記。這是方案C §五「計算結果落地」的直接依據。

### 2.2 Sarah 的作業規則（原文出處）

✅ `From Sarah\大胖子表邏輯.xlsx` 工作表1：

- 第 1～2 列：大胖子表依每票 BOL Date 分週更新、財務按月結帳；同一週跨月或跨年時，需要讓 Wendy 輸入月及年截止日參數。
- 第 3～5 列：下載 Export Documents 是為了跟 Coversheet 核對金額，以及列印留存退稅備查文件。
- 第 6～9 列：退稅備查文件有兩種——出口報關文件、BOL 提單；預計以 BOL 為單位讓使用者整包下載。
- 第 11 列：以 BOL 為單位，同一票不同工廠的紙本發票要全部收到才能申請退稅。
- 第 15～16 列：資料來源含 PBSC 參數（Payment term / TAX）；工廠實際到票日、實際退稅日是依實際情況人工輸入。

### 2.3 會計系統事實（沿用交接摘要 §6.5）

- QuickBooks 只有美國公司在用；NBZH、HKKW、SGMV 等亞太公司各有自己的會計系統。出口公司（中國）用哪一套、分錄怎麼進去（手工／檔案／介接）待會計回覆退稅 Q2。
- ✅ AP 現有的傳票匯出只有 QuickBooks IIF 一種：`APMgmt.aspx.cs` 的 `ExportIifForQuickbook`（第 2024～2058 行）從 `ReportManager.GetJournalReport` 取 `C_AP_Journal` 列，`SetTxtForQuickbook`（第 2060 行起）以 `!TRNS／!SPL／!ENDTRNS` 格式輸出；第 2090 行把「SPL 列科目代號以 2101 開頭」的群組視為 AP 傳票另行排版。這個匯出對出口公司沒有用處。
- ✅ `C_AP_Journal` 沒有幣別欄位：`JournalModel.cs` 全部屬性為 UID、ChartOfAccountUID、Type、PayByUID、PayToUID、ID、PostDate、Amount、BelongToType、BelongToUID、BelongToID、Status 與四個建立／修改欄位（第 31～107 行）。

### 2.4 AP 可沿用的資產（本期實地查證）

- **CRUD 清單頁範本** `Module/AccountsPayable/ChartOfAccountMgmt.aspx(.cs)` ✅：
  - 版面：`MainPanel1`（VBoxLayout）＋ TopBar 查詢列（MultiCombo／TextField／GO／Add／Delete）＋ `MainGrid`（CheckboxSelectionModel、PagingToolbar 含頁大小）＋ `Win4Editor` Modal 視窗內 `Form4Editor`（`.aspx` 第 72～265 行）。
  - 後端：`LoadData`（DirectMethod，第 51 行）、`OpenEdit`（第 196 行）、`ExecuteSave`（第 238 行）、`ExecuteDelete`（第 248 行）、`Save` 以 `model.UID == Guid.Empty` 分新增／更新（第 132 行）。
  - 注意：它用的是 `AEP.PBSC.C.DI.Agent.CompanyObjectFactory`（第 187～192 行），不是 `APObjectFactory`；公司下拉用 `DrKnowAll.GetCorporate()`（第 29 行）；`SessionMemberInfo.GetGroups()` 的公司隔離邏輯被註解（第 91～103 行），與方案C §四-3 一致，本期不處理。
- **頁籤註冊點** `APMgmt.aspx` 的 `MainTabPanel`（`IDMode="Static"`，第 192 行）✅：第 1355～1377 行是四個 `<ext:Panel>` ＋ `<Loader Mode="Frame" Url="~/Module/AccountsPayable/…">`（PayableMgmt、PaymentMgmt、NonAPMgmt、BankReconciliationMgmt），第 1380 行 `</ext:TabPanel>`。
- **三頁籤殼** `PayableEdit.aspx(.cs)` ✅：Overview／Comment／Attachment 三個 Panel 以 Frame Loader 延後載入（`.aspx` 第 10～36 行）；code-behind 把 `uid`、`_BelongToType`、`_ResourceUID`、預設資料夾名（= enum 名稱）放進 Hidden 欄位（`.aspx.cs` 第 27～30 行），Attachment 頁籤載入 `~/Module/Public/AttachMgmt.aspx?btp={BelongToType}&btu={UID}&ruid={ResourceUID}&df={資料夾名}`（第 63 行）。
- **附件機制** ✅：
  - `AttachMgmt.aspx.cs`：以 `DocumentationCentral.ClientAPI.AttachmentAPI.GetTree(parameters)` 取資料夾樹，參數 `Belong_To_Type`／`Belong_To_UID` 來自 QueryString（`buildNodes`，第 60～68 行）；檔案清單 `GetAttachments(category_uid)`（`LoadData4Grid`，第 179 行）；刪除 `DeleteAttachment(uid)`（第 219 行）；單檔下載 URL 為 Documentation Central 的 `api/File?AttachmentUID={0}&accesskey=…`（第 19、26 行），前端 `onDownload_Click` 以隱藏視窗 Loader 逐檔下載（`.aspx` 第 277～290 行）。
  - `AttachmentUploadPage.aspx.cs`：上傳打 Documentation Central `API/Attachment/`，允許副檔名 `jpeg,jpg,txt,pdf,doc,docx,xls,xlsx,png`，帶 btp／btu／預設資料夾名／帳號／加密 token（第 14～21 行）。
  - `BelongToTypes` 列舉定義在 **sibling repo** `D:\Source Code\AEP\Compulsion\AEP.Compulsion\Enums\BelongToTypes.cs`（命名空間 `AEP`，第 8～29 行）：Payable=600、PayableItem=610、Payment=620、PaymentItem=630、BankReconciliation=640、NonAP=650、PostOffice=6000、CAP_SalesOrder=55660、CAP_TotalSolutionImportOrder=55661。AP 站的 `Bin\` 放的是 `AEP.Compulsion.dll`。另有 `YAEP\YAEP.Constants\BelongToTypes.cs` 一份內容不同的同名列舉（含 User、Party、Order 等），AP 站沒有用它。
- **關帳** ✅：`C_AP_Close` 欄位為 UID、PayByUID、ClosingDate、Status 與四個建立／修改欄位（`CloseModel.cs` 第 19～54 行）。`CloseRepository.GetLastestClosgingDate` 是 `SELECT MAX([ClosingDate]) FROM [C_AP_Close] WHERE [PayByUID] = @PayByUID`（第 84～107 行）。`CloseManager.Create` 拒絕 `ClosingDate <= 最新關帳日`（第 51 行），只能往後推。各頁的 `CheckClosed` DirectMethod 拿 `model.PostDate <= closingDate` 判斷（`NonAPMgmt.aspx.cs` 第 145～159 行、`PayableView.aspx.cs` 第 1004～1018 行），BLL／DAL 沒有檢查。
- **傳票寫法** ✅：`JournalManager.CreateNon`（第 657～734 行）示範一借一貸：TRNS 列金額為正、SPL 列金額為 `-1 * Amount`，兩列同 `BelongToType／BelongToUID／BelongToID`，以 `Repository.CreateBatch` 一次寫入；`NonManager.CreateAndJournal`（第 27～61 行）先建主檔再呼叫它，**沒有** TransactionScope 包住兩步。
- **五層新增實體的步驟** ✅（repo `CLAUDE.md`「Adding a new entity」＋ csproj 實查）：Models（`models\*.cs`、`enums\*.cs`，`AEP.PBSC.C.AP.Models.csproj` 第 50～69 行一帶）→ InterfaceLayer（`I{X}Manager／I{X}Repository／I{X}Parameterize`，`AEP.PBSC.C.AP.InterfaceLayer.csproj` 第 87～89 行為 Close 的三行）→ BLL（`{X}Manager`、`{X}SearchParameters`，`AEP.PBSC.C.AP.BLL.csproj` 第 73～74 行）→ DAL（`{X}Repository : AbstractRepository<TModel>`，`AEP.PBSC.C.AP.DAL.csproj` 第 59 行）→ `APObjectFactory.InitContainer()` 註冊三件組並加 `Create{X}Manager()`／`Create{X}SearchParameters()`（第 72～74 行為 Close；跨實體相依以註冊名字串宣告，如第 77 行 `RegisterManager<INonManager, NonManager>("JournalManager")`）。全部是 classic csproj，新檔要手動加 `<Compile Include>`。
- **Model 慣例欄位** ✅：`PayableModel` 的 `UID`（Guid，`[AEP.Attributes.DbColumn("UID", IsPrimaryKey = true)]`）、`Status`（int）、`CreatedBy／CreatedOn／ModifiedBy／ModifiedOn`（第 19、202～222 行）；類別掛 `[Dapper.Contrib.Extensions.Table("C_AP_…")]` 與 `[AEP.Attributes.DbTable("C_AP_…")]`（第 10～11 行）；建構子 `(bool IsNew)` 為 true 時給 `Guid.NewGuid()`（第 229～235 行）。
- **工廠付款條件天數已在 Payable 層落地** ✅：`FactoryInvoiceAgent` 建立 Payable 時寫入 `PaymentTermID／PaymentTermDueDays`（第 216～229 行）；出口公司模式以 `GetNearestFriday(BILL_OF_LADING_DATE)` 當基準日，`DueDate = 基準日 + PaymentTermDueDays`（第 236～251 行）。`PaymentTermModel`（`AEP.PBSC.C.Models`）有 `DueDays` 欄位。

### 2.5 Phase 2 提供的前置

- `C_PM_BOL`（BOL 主檔：UID、BOL_NO、BillOfLadingDate、ExportCompany、WeekNo／WeekYear…）與 `C_PM_BOL_Payable`（BOLUID、PayableUID、SourceImportType，唯一索引 `(BOLUID, PayableUID)`）。命名前綴 `C_PM_` 暫定（Phase 2 §三、§八 #1）。
- ⛔ Phase 2 的表未就位前，本期的退稅單沒有掛點；本期所有與 BOL 的關聯都以 `C_PM_BOL.UID` 為鍵。
- 交接摘要 §4 的待裁定「新模組專案骨架由 Phase 2 先建」會決定本期的檔案放在 AP 既有五層專案內，還是獨立專案；§五-1 以「放在 AP 五層專案內」描述，若裁定獨立專案，步驟相同、路徑改掉即可。

---

### 2.6 使用者提供的申報表與實際作業（2026-11-06 Ellyn 提供，Steve 轉交）

✅ 檔案在 `From Ellyn\退稅\`，會議紀錄在 `Payment Mgmt\Recap.docx`（2026-11-06，ED／Steve／Jason／Fizz／Sarah；Steve 2026-11-09：這份是整理老闆指定原則的紀錄，**須遵守**，逐條對照見 §2.7）。

- **實際流程**：Ellyn 到中國稅務局的「出口退稅申報系統」申報，之後下載兩張表：「外贸企业出口退税**进货明细申报表**」與「**出口明细申报表**」，檔名含「申报年月申报批次【202609-001】」。退稅額與表上一致，7 個工作天內退稅；金額或日期有問題時稅務局會主動電話通知。會議方向：之後 Ellyn 把這兩張表上傳到系統，系統自動抓退稅額與日期對應到 Cover Sheet II（大胖子報表）；允許 1 美元內的誤差；退稅有延遲、或實際金額／日期與預計不同時以底色標示（AR Past Due 概念）；Cover Sheet II 依權限決定不同使用者看到的欄位。
- **兩張表的表頭相同**：第 2 列「纳税人识别号」「申报年月：2026年09月」「申报批次：001」，第 4 列「申报退税额：5,412,856.22」，第 5 列增值稅／消費稅分項。每頁重複表頭，頁尾「第N页/共N页」。
- **进货明细申报表欄位**：序号、关联号、税种、凭证种类、进货凭证号（增值稅專用發票號）、供货方纳税人识别号、开票日期、出口商品代码、商品名称、计量单位、数量、计税金额、征税率、退税率、可退税额、备注。202609-001 批次共 1,163 列，可退税额加總＝表頭申報退稅額。
- **出口明细申报表欄位**：序号、关联号、出口发票号、出口货物报关单号、代理出口货物证明号、出口日期、出口商品代码、出口商品名称、计量单位、出口数量、美元离岸价、申报商品代码、退（免）税业务类型、备注。同批次共 1,043 列。
- **关联号**：17 碼＝申报年月（6）＋批次（3）＋序號（8），是進貨列與出口列的對應鍵（一個关联号可對多張進貨發票）。
- **`2026年出口退税明细20260901.xlsx`**：每月一個工作表放該批次的進貨明細，`2026SUM` 工作表每月一列：出口額（美元）、退稅額（人民幣）、申報日期、退稅時間（申報後 2～7 天入帳）。

對本期設計的影響（◻，列入 §十 #20）：

- **申報與入帳的單位是「申報批次」（申報年月＋批次，每月一批），不是 BOL。** 一個批次涵蓋上千個关联号、多張報關單。§四-1 以 BOL 為單位的退稅單仍可保留為「預估」層；實際申報與入帳要多一層批次實體（§四-3 的 `C_PM_TaxRefund_Batch` 正好對應），批次的可退稅金額＝表頭申報退稅額、實際退稅金額與入帳日由使用者依銀行登錄。
- **批次與 BOL 的對應**：出口明細的「出口货物报关单号」是能回到 PBSC 報關資料、再回到 BOL 的鍵。〔查證 2026-11-08〕PBSC 端的海關預錄單（PBSCB-4662，React 頁 CustomPredeclaration，API 在 `D:\Source Code\WEB\PBSC.CAP.WebApi`）存在 `B_Customs_Declaration_Summary`（主檔：`ID` = 預錄單號 PCD#、`CustomNO`、`CAPNO`、`BOLNO`、`Status` 0 Delete／100 Draft／200 Confirmed／300 ContractSend）與 `B_Customs_Declaration_Detail`（以 `SummaryUID` 接主檔，存 InvoiceNo、ExportCompany、FPONO、VendorNO、HSCode、Qty、Amt）；對回 BOL 的鍵是 `B_Customs_Declaration_Summary.BOLNO = PO_BOL.BOL_NO`（`CustomPredeclarationRepository.cs` 第 429～430、462 行）。〔Steve 確認 2026-11-09〕報關單號就存在 `B_Customs_Declaration_Summary`，對應欄位是 `CustomNO`（由前端存檔帶入，程式不自動產生）。比對時注意申報表的「出口货物报关单号」是 21 碼＝報關單號 18 碼＋項號 3 碼，要取前 18 碼對 `CustomNO`。〔Dev 抽查 2026-11-09，腳本 `抽查-CustomNO填寫完整度_Dev.sql`〕Dev 的這張表只有 95 筆（71 筆已刪、24 筆有效），有效資料 ETD 最晚 2025-04-10，是 PBSCB-4662 開發期的測試資料；2026 年 NBCP-E 185 張 BOL 沒有任何一張有預錄單，Ellyn 202609 批次 106 張報關單號在 Dev 一張都對不到。所以 **Dev 看不出填寫完整度，要在正式站跑**（正式站版 `抽查-CustomNO填寫完整度_Production.sql`，多一段 2c）。Dev 看得到的兩個現象要在正式站驗證：(1) `CustomNO` 沒有空值，但 24 筆裡 23 筆等於預錄單號 `ID`，只有 1 筆是「E 開頭預錄單號→18 碼數字報關單號」的改法，表示前端存檔時 `CustomNO` 多半直接帶預錄單號，報關後不一定改成正式報關單號；(2) 預錄單號有兩種格式：18 碼數字（海關代碼開頭，與申報表报关单号同格式）和 `E`＋17 碼（單一窗口統一編號），後者對不到申報表。另外 PBSC 的出口公司代碼是 `PO_BOL.EXPORT_COMPANY` 的 `NBCP-E`／`TJZYJ-E`／`DJCP-E`，AP 畫面用的 NBZH／TJZHJ 要建對照。〔Steve 2026-11-09〕TJZHJ 與 TJZYJ-E 是不同家公司。Dev 的 PO_BOL 2025 起的出口公司代碼（DJCP-E、HBDR-2-E、HBSZ-E、IDBR-E、KFC、MYBE-E、MYCP-E、MYEF-E、MYLW-E、MYSP-E、NBCP-E、PKAM-E、TJZYJ-E、TWJH-E、XMZT-E）裡沒有看起來對應 TJZHJ 的，NBZH 對 NBCP-E 也只是猜測，兩家在 PBSC 的實際代碼都要跟使用者確認，正式站第 6 段的出口公司清單可以一起看。`Status` 另有 310 PartiallySend。兩張表的 DDL 不在 `~SQL`。注意 `CustomClearance`／`CustomClearance_PO_BOL` 是美國進口清關（EntryNumber），不是出口報關單；對上之後，BOL 層的實際退稅額＝該 BOL 所屬报关单對應的进货列可退税额加總。
- **差異**：Q3 已答帳上不處理；畫面上用容許值（會議說 1 美元）標示超過者，使用者再展開明細逐筆看。
- **互動雛型**已照這套做：`docs\雛型-退稅入帳登錄.html` 可直接上傳 Ellyn 的兩張 .xls，同批次合併成一列，點明細筆數展開（2026-11-06 用 202609-001 兩張原檔實測：進貨 1,163 列、出口 1,043 列、申報退稅額 5,412,856.22 全部讀到）。

### 2.7 老闆指定原則（`Payment Mgmt\Recap.docx`，須遵守）與本文對應

✅ Steve 2026-11-09：Recap.docx 是整理老闆（ED）指定原則的會議紀錄，設計要照做。下表逐條對照，「本文對應」沒寫到的已在本版補進去。

| # | 原則（Recap 原文摘要） | 本文對應 | 狀態 |
|---|---|---|---|
| R1 | 退稅數據來源：Ellyn 上傳进货／出口明细申报表，系統自動抓退稅額與日期對應到 Cover Sheet II | 上傳解析＝§2.6、§5.2 雛型；退稅額取表頭「申报退税额」與逐列「可退税额」 | 符合。但兩張表只有出口日期與开票日期，**沒有申報日、退稅時間、入帳日**（§2.6 查證 2026-11-09），所以「日期」能自動帶的只有出口日期；申報日與實際退稅日仍由使用者登錄（§3.3）。這個落差要讓老闆知道 |
| R2 | 允許 1 塊美金的誤差值；Ellyn 現行在大胖子表記錄、不作處理 | 容許值參數（雛型預設 1.00）、Q3 帳上不處理只記錄（§3.2、§5.3 第 5 步） | 符合。幣別待確認：退稅額是人民幣，1 美元要換算成多少人民幣、匯率取哪一天（§十 #21） |
| R3 | 有 Delay 退稅加底色顯示（AR Past Due 概念）：實際退稅金額與日期跟預計不同就加底色 | 清單頁與 Cover Sheet II 的底色規則（§5.2「底色規則」、§八） | 本版補上。§3.3 原寫「逾期未入帳提醒不做」指的是主動通知；畫面底色不是通知，要做 |
| R4 | Cover Sheet II 依使用權限區分欄位，不同使用者看到的欄位不同 | Cover Sheet II 是 Phase 3 報表，欄位權限交 Phase 3（§八、§十一）；本期清單頭的欄位不分權限 | 交 Phase 3，本文只登記 |
| R5 | Cover Sheet：允許 0.01～1 元誤差，誤差範圍內直接使用出口報關數據；BL 會確認 0.01 誤差原因 | 不在本期範圍（Cover Sheet 屬 Phase 3，與 Cover Sheet 小數誤差議題相關） | 轉 Phase 3 session |
| R6 | TJ Cover Sheet 週二才能導出（等 Inland Freight 帳單） | 資訊，不影響本期設計 | — |

### 2.8 大胖子表 `2015-2024` 頁籤：使用者看申報歷程的方式（Search 頁的範本）

✅ Steve 2026-11-09：使用者習慣叫這份檔案「大胖子表」（`From Sarah\2024_NBCP EXPOR_NEW 20240717(大胖子表).xlsx`），其中 `2015-2024` 頁籤記錄申報歷程，要融入退稅功能：**Search 頁查出來的樣子要像這個頁籤，需要細項再點進去看**。

頁籤結構（2026-11-09 逐月核對 2023～2024 數字）：

| 層 | 內容 | 欄位（Excel 原文） | 核對結果 |
|---|---|---|---|
| 年 | 一列年份標題，年底一列合計 | 2015年～2024年 | 每年 12 個月份區塊 |
| 出口月份 | 每月一列主檔 | 年/月份、出口金额（美元）、应退税额（人民币）、已退税额（人民币）、未退稅額、已出口未申報（＝未退稅額） | 已退稅額＝該月各次申報金額加總（逐月相符）；未退稅額＝應退−已退 |
| 申報次 | 主檔列與其下的子列，每次申報一列，金額填在「第 N 次申報金額」那一欄 | 申報日期、申報退稅月份（如 `2024/3-`）、第一次～第九次申報金額、實際退稅日期 | 一個出口月份最多 9 次申報（第 9 欄用過 10 次）；同一天的申報會出現在多個出口月份底下，各填該月分到的金額 |
| 月底小列 | 每月區塊最後一列只有一個數字（G 欄） | 無標題 | ＝已退＋未退−應退，即該月的**退稅差異**（2024/3 為 −63.20、2023/2 為 −1,220.83） |
| 狀態欄 | 已出口申報待退／已出口已申報／已出口未申報 | T／U／V 欄 | 前兩欄幾乎沒用（全 0），只有「已出口未申報」有值＝未退稅額 |

對設計的意義：使用者看退稅不是看一張 BOL，而是**先看出口月份的進度**（應退多少、退了多少、還剩多少、差多少），再往下看是哪幾次申報，最後才看單張 BOL。本文 §5.2 的 Search 頁依此改成三層。

## 三、設計前提：會計三題

### 3.1 Q1 認列時點 —— 三個選項對資料模型與分錄的影響

✅ 2026-11-06 會計口頭回覆（Steve 轉述）：目前實務是在**收到退稅匯款時**做「借 指定銀行會計科目（NB 目前都用中國銀行）／貸 應收出口退稅」。入帳時貸應收，表示應收在更早的時點已經借記過，所以不是 (c) 現金基礎。**Steve 裁定暫選 (b) 申報時認列**，本文其餘各節以 (b) 為準；下表保留三個選項供對照。仍待會計補的是「借 應收出口退稅」實際發生的時點與貸方科目（§十 #1）。四個時點與 `退稅認列時點三選項.png` 一致（1 出貨 → 2 付工廠貨款 → 3 向稅局申報 → 4 稅款入帳）。

| 項目 | (a) 出貨／貨款確定時認列 | (b) 申報時認列 | (c) 實際入帳才認列（現金基礎） |
|---|---|---|---|
| 認列分錄的時點 | 退稅單建立（時點 1） | 狀態改為「已申報」（時點 3） | 狀態改為「已入帳」（時點 4） |
| 認列分錄 | 借 應收出口退稅 ／ 貸 ？ | **借 應收出口退稅 ／ 貸 ？（科目待會計）** | 無（只有入帳分錄） |
| 入帳分錄 | 借 銀行 ／ 貸 應收出口退稅 | **借 指定銀行科目（每家出口公司各自設定；NB＝中國銀行）／ 貸 應收出口退稅** ✅ 會計已確認 | 借 銀行 ／ 貸 ？ |
| 差異處理 | 沖銷應收退稅（Q3） | 沖銷應收退稅（Q3） | 不過帳，只記錄差異 |
| 整筆不退稅（轉內銷） | 全額沖回應收 | 已申報者全額沖回；未申報者不過帳 | 不過帳 |
| 資料模型要多加的 | 分錄紀錄表、應收科目、沖銷紀錄 | 同 (a) | 入帳分錄紀錄表（若 Q2 要入帳） |
| 月結看得到的 | 自出貨起的未收退稅 | 自申報起的未收退稅 | 不出現應收 |
| 凍結依據日 | B/L Date（建單） | 申報日 | 實際退稅日 |

三個選項共同的部分（不受答案影響，本期一定做）：應退稅額在建單時算出並落地；退稅單、申報批次、狀態流、備查文件、R～X 欄位供應。

### 3.3 使用者作業習慣：收到款才回頭補資料

✅ 使用者（2026-11-06，Steve 轉述）：操作習慣上會等**真正收到退稅款**，才把前面作業該填的資料（發票收齊、申報日、申報金額）一次補齊。這件事對設計的影響比 Q1 選哪個還大：

- **時點 1 不能靠人**：應退稅額、預計退稅日由系統在建單時自動算好落地（§四-1），使用者不用填。
- **時點 2～4 多半同一天登錄**：狀態流仍是 200 → 300 → 400 逐步推進（§四-6），但入帳登錄畫面要能一次填完「紙本到票日、申報日／批次、實際退稅日、實際退稅額」，由 BLL 內部依序推進並各自寫分錄；不能要求使用者分三天、三個畫面操作（§五-3 第 4 步）。
- **認列分錄會補登在過去的日期**：(b) 的認列分錄歸屬日＝申報日，補登時申報日常常已落在上個月甚至更早。歸屬日落在已關帳月時怎麼辦（照申報日倒填、或改掛登錄日所在的開放月）要會計定（§十 #19）；凍結檢查一律用歸屬日，不用登錄日（§七）。
- **主動提醒／催辦不做，但畫面底色要做**：既然使用者不會在申報當下進系統，「待申報提醒」「逾期未入帳提醒」這類主動通知沒有人會看，本期不做。老闆原則 R3（§2.7）要求延遲與差異加底色，這是進畫面才看到的標示，清單頁與 Cover Sheet II 都要有（§5.2「底色規則」）。
- **報表 U／V 欄在入帳前多半空白**：入帳前使用者能看的日期只有系統算的 T（預計退稅日）；Phase 3 報表的欄頭要讓人看得出 U／V 是補登值。

### 3.2 條件項：若會計答 X 則加做 Y

- **Q1 暫定 (b)（2026-11-06）** → 本期做：分錄紀錄表 `C_PM_TaxRefund_Entry`（§四-5）、出口公司的「應收出口退稅」科目與每家出口公司各自的指定銀行科目（在 `ChartOfAccountMgmt` 以出口公司為 Company 建立）、狀態改 300 時產生認列分錄、狀態改 400 時產生入帳分錄、差異與整筆不退稅的沖回分錄（隨 Q3）、月結凍結涵蓋未收退稅。認列分錄的貸方科目等會計回覆後填入參數，不寫死。
- **(c) 不採**：會計實務已有應收出口退稅科目在跑。若會計之後改口為 (a)，只差認列分錄的觸發點從狀態 300 改到建單，資料模型不變。
- **Q2 清單回覆（2026-11-06，會計填於退稅清單「會計回覆」欄，Steve 確認）：「要」入出口公司會計系統；收款分錄貸方＝應收出口退稅（與 Q1 一致）；認列分錄的借貸科目那一格空白。** 哪一套系統、怎麼進去（手工／檔案／介接）沒有答 → 本期先建分錄紀錄表（§四-5），匯出格式等 Q2 補答（檔案格式、欄位、科目代號）；◻ **不建議寫進 `C_AP_Journal`**，理由：它沒有幣別欄位（§二-3），既有匯出只有 QuickBooks IIF，且 IIF 排版把 2101 開頭科目當 AP 處理（§二-3），對出口公司的會計系統不適用。若會計要求與 AP 傳票同表同報表，再改為寫 `C_AP_Journal`（BelongToType 用本期新值），此時 `ReportRepository.GetJournalReport` 的 SQL（INNER JOIN `Core_Group` 為 PayBy、`C_ChartOfAccount`）✅ 會直接把它納入 AP Journal Report。
- **若 Q2 補答為「手工登打」** → 分錄紀錄表保留，匯出改成給會計照抄的清單（照 `APMgmt.aspx.cs` 的 EPPlus 範本）。
- **Q3 清單回覆（同上，會計填寫）：差異「科目不紀錄、也不處理，只記錄在胖子表上自己知道」** → 本期：差異只落在退稅單的 `Difference` 欄與報表 X 欄，**不產生沖銷分錄、不需原因代碼**，Remark 自由文字即可；§四-5 的差異沖銷類型不做。
- **Q3 沒答到的兩件事**（§十 #3）：(1) 整筆不退稅轉內銷時，已在狀態 300 認列的應收出口退稅要不要沖回，若帳上也不處理，應收會永遠掛著；(2) 認列分錄的金額是應退稅額（S）還是申報金額——若兩者不同而差異又不處理，應收出口退稅會留下殘額。這兩題決定 §四-5 的 EntryType 3 要不要做。

---

## 四、資料模型（◻ 提案）

落點依方案C 定案：獨立模組、自有資料表，不改 `C_AP_*` schema；表名前綴暫用 `C_PM_`（與 Phase 2 同一個待決項）。所有表都比照 `PayableModel` 慣例：`UID` uniqueidentifier PK、`Status` int、`CreatedBy／CreatedOn／ModifiedBy／ModifiedOn` ✅。

### 4.1 退稅單 `C_PM_TaxRefund`（一張 BOL 一筆）

| 欄位 | 型別 | 來源 | 說明 |
|---|---|---|---|
| UID | uniqueidentifier PK | 系統 | |
| BOLUID | uniqueidentifier | `C_PM_BOL.UID` | 唯一索引；不加實體 FK（跨模組慣例同 Phase 2 §3.2） |
| ExportCompanyUID | uniqueidentifier | `C_AP_Payable.PayByUID`（出口公司 Core_Group） | 查詢、凍結、分錄都以它為公司別 |
| Currency | nvarchar | 固定 | ◻ 一律 RMB（待確認，見 §十 #8） |
| FactoryAmount | decimal(18,2) | 建單時加總工廠 Payable 金額 | 快照，之後不隨 Payable 變動；Y 欄 |
| TaxRate | decimal(9,4) | 建單當下的退稅率參數 | R 欄；落地 |
| TaxDivisor | decimal(9,4) | 建單當下的參數 | 1.13；落地（是否固定待確認） |
| RefundAmountExpected | decimal(18,2) | 計算 | S 欄 = ROUND(FactoryAmount ÷ TaxDivisor × TaxRate, 2)，層級見 §四-4 |
| PaymentTermDueDays | int | 建單當下 | 落地；多工廠時取法待確認（§四-4） |
| PaymentDueDate | date | 計算 | Z 欄「出口起算付款日」；公式待確認（§四-4）；算不出時為 NULL |
| ExpectedRefundDate | date | 計算 | T 欄 = PaymentDueDate + 90；PaymentDueDate 為 NULL 時亦 NULL |
| InvoicesAllReceivedOn | date | 人工／由對照表推得 | 紙本發票全部收齊日；為 NULL 不得申報 |
| BatchUID | uniqueidentifier | `C_PM_TaxRefund_Batch.UID` | 申報後才有值 |
| DeclarationDate | date | 由批次帶入 | U 欄；冗餘存一份方便報表 |
| ActualRefundDate | date | 人工 | V 欄 |
| ActualRefundAmount | decimal(18,2) | 人工 | W 欄 |
| DifferenceAmount | decimal(18,2) | 計算 | X 欄 = ActualRefundAmount − RefundAmountExpected；入帳時寫入 |
| DifferenceReasonCode | int | 人工 | 條件項（Q3）；未啟用前為 NULL |
| Status | int | 狀態流 | 見 §四-6 |
| Remark | nvarchar | 人工 | 承接 X 欄的文字備註 |

### 4.2 退稅單 ↔ 工廠 Payable 對照 `C_PM_TaxRefund_Payable`

◻ 兩種做法，差異如下，待裁定（§十 #7）：

- **做法 A：直接沿用 Phase 2 的 `C_PM_BOL_Payable`，不另建表。** 退稅單以 `BOLUID` 找 Payable，再以 `SourceImportType` 篩出工廠型別。好處是零新表；缺點是沒有地方放「這張工廠發票的紙本到票日」與「建單當下的 Payable 金額快照」，而「紙本發票全部收齊」是申報的前置條件（§二-2 第 11 列），只能退而求其次在退稅單層放一個整單的收齊日。
- **做法 B：自建 `C_PM_TaxRefund_Payable`。** 欄位：UID、TaxRefundUID、PayableUID、PayableAmount（快照）、RefundAmount（Payable 層應退稅額，僅在 §四-4 選 Payable 層計算時使用）、PaperInvoiceReceivedOn（紙本到票日，人工）、Status（例如 0 = 未到票、1 = 已到票、−1 = 排除）、四個建立／修改欄位；唯一索引 `(TaxRefundUID, PayableUID)`。建單時從 `C_PM_BOL_Payable` 複製一份工廠 Payable 清單進來。好處是逐張發票的收齊狀態與金額快照都有落點，而且 Payable 事後被作廢或改金額時，退稅單的數字不會跟著變（符合方案C §五）；缺點是多一張表、多一個同步點（Payable 作廢時要提醒使用者重算或排除）。

本文以做法 B 撰寫後續章節；若裁定做法 A，§五-3 的「標記發票收齊」改為整單一個日期欄。

### 4.3 申報批次 `C_PM_TaxRefund_Batch`

✅ 依據：`2015-2024` 工作表同一月份有多達九次申報金額（§一）。

| 欄位 | 型別 | 說明 |
|---|---|---|
| UID | uniqueidentifier PK | |
| ExportCompanyUID | uniqueidentifier | 一個批次只屬於一家出口公司 |
| BatchNo | nvarchar | 人工或系統編號（規則待定） |
| DeclarationDate | date | 申報日；加入此批次的退稅單 `DeclarationDate` 由此帶入 |
| DeclaredAmount | decimal(18,2) | 批次內退稅單 `RefundAmountExpected` 合計；落地 |
| ReceivedAmount | decimal(18,2) | 批次內 `ActualRefundAmount` 合計；入帳時更新 |
| Status | int | 0 = 草稿、1 = 已申報、2 = 已入帳、−1 = 作廢（◻） |
| Remark | nvarchar | |

### 4.4 應退稅額在哪一層算（◻ 待確認，§十 #6）

- **BOL 層：** `RefundAmountExpected = ROUND(Σ PayableAmount ÷ 1.13 × TaxRate, 2)`，只做一次四捨五入。
- **Payable 層再加總：** 每張工廠 Payable 各算 `ROUND(PayableAmount ÷ 1.13 × TaxRate, 2)` 存在 `C_PM_TaxRefund_Payable.RefundAmount`，退稅單取其總和。
- 兩者的差距只在四捨五入：最多每張 Payable 差 0.005，一張 BOL 有 N 家工廠時整票最多差約 0.005 × N。✅ Excel 是逐列（CAP# × 工廠）四捨五入（§二-1），**若要「與 Excel 逐週比對一致」做到分毫不差，要選 Payable 層**；若業務接受整票一次四捨五入，BOL 層較簡單但驗收要訂容差。
- 另一個要一起決定的：`PaymentTermDueDays` 在多工廠時取哪一家。Excel 每列一家工廠，Z 各自不同；退稅單一張 BOL 一筆，只能存一個 `PaymentDueDate`。◻ 提案：取最晚的 `DueDate`（最保守的預計退稅日），各工廠的到期日仍可從 `C_AP_Payable.DueDate` 查到。
- **`PaymentDueDate` 的公式本身也有兩套** ✅：Excel Z 欄 = B/L Date + 付款條件天數 + 3；AP 的 `FactoryInvoiceAgent` 出口公司模式 = 最近的星期五（含當日）+ `PaymentTermDueDays`（第 236～251 行）。兩者不相等。方案C §6.2 與交接摘要 §6.5 只記了 Excel 這套。◻ 提案：直接沿用 AP 已落地的 `C_AP_Payable.DueDate`（多工廠取最晚），不再另算，理由是它才是出口公司實際排付款的依據；若業務堅持照 Excel，則建單時另算並存，兩者都要落地。
- Z 算不出來的情況（Excel 第 22 列 `#N/A`）：Payable 的 `PaymentTermDueDays = 0` 且 `PaymentTermUID = Guid.Empty`（`FactoryInvoiceAgent` 第 224～229 行找不到付款條件時的寫法 ✅）→ `PaymentDueDate`、`ExpectedRefundDate` 留 NULL，清單頁以警示色顯示，不得默默帶 B/L + 3 + 90。

### 4.5 分錄紀錄 `C_PM_TaxRefund_Entry`（Q1 暫定 (b)，本期要建；Q2 若答不入帳，仍保留為內部紀錄與匯出來源）

| 欄位 | 型別 | 說明 |
|---|---|---|
| UID | uniqueidentifier PK | |
| TaxRefundUID | uniqueidentifier | |
| EntryType | int | 0 = 認列、1 = 入帳、3 = 整筆沖回（◻，待 §十 #3）；差異沖銷不做（Q3 回覆：差異帳上不處理） |
| PostDate | date | 歸屬日：認列＝申報日、入帳＝實際退稅日、整筆沖回＝登錄日；補登時申報日落在已關帳月的處理待決（§十 #19） |
| Amount | decimal(18,2) | 正數；借貸方向由 EntryType 與科目決定 |
| Currency | nvarchar | RMB |
| DebitAccountUID／CreditAccountUID | uniqueidentifier | `C_ChartOfAccount.UID`，科目由會計指定（圖中的「？」） |
| ExportedOn | datetime | 已匯出給會計系統的時間；NULL = 未匯出 |
| Status | int | 1 = 有效、0 = 作廢 |

一借一貸兩列合併成一筆（與 `C_AP_Journal` 的一列一科目不同），是因為本表不進 AP 的傳票報表；若 Q2 裁定要寫 `C_AP_Journal`，就改用 `JournalManager.CreateNon` 的兩列寫法 ✅（§二-4）。

### 4.6 狀態流（◻）

狀態值比照 `PayableStatus` 用間隔整數，方便日後插入：

| 代碼 | 狀態 | 進入條件 | 此狀態可改的欄位 |
|---|---|---|---|
| 100 | 草稿 | BOL 有工廠 Payable 時系統自動建單 | Remark、TaxRate（重算）、排除某張 Payable |
| 200 | 發票收齊 | 對照表所有 Payable 都有紙本到票日 | 同上；可撤回到 100 |
| 300 | 已申報 | 加入批次並填申報日 | 僅 Remark；撤回批次則回 200（規則待定，§十 #14） |
| 400 | 已入帳 | 填實際退稅日、實際退稅額；系統算差異 | Remark（差異不記科目、不分原因，Q3） |
| 500 | 差異已確認 | 差異≠0 的單由使用者按「確認差異」（只記錄，不過帳，Q3）；差異＝0 的單入帳時直接到 500 | Remark |
| 900 | 不退稅轉內銷 | 人工，任何狀態皆可進入；已到 300 以上者產生整筆沖回（Q3 定細節） | Remark |
| 0 | 作廢 | 人工；BOL 被 Phase 2 作廢時連動 | 無 |

規則：

- 不可跳狀態（100 → 300 不允許）；每次狀態變更寫 `ModifiedBy／ModifiedOn`，並在 BLL 檢查凍結（§七）。
- 但允許**一次補登**：入帳登錄畫面可同時提供到票日、申報日／批次、實際退稅日與金額，BLL 收到後依 200 → 300 → 400 的順序逐步推進、逐步寫分錄，等同使用者分三次操作（§三-3）。
- `RefundAmountExpected`、`TaxRate`、`TaxDivisor`、`PaymentTermDueDays`、`PaymentDueDate`、`ExpectedRefundDate` 在 200 之後唯讀；100 時允許「重算」（例如稅率參數輸錯），重算也只是重寫這幾欄，不回頭看參數表的最新值。
- 一張 BOL 只能有一張非作廢的退稅單（`BOLUID` 唯一索引搭配 `Status <> 0` 的篩選索引）。

### 4.7 參數：退稅率與分母（◻）

- 邏輯檔說退稅率來自「PBSC 參數（TAX）」（§二-2），但 `InvoiceImporter` 的 `PBSCContext.cs` 沒有讀任何稅率欄位（§一 的 grep）。PBSC 端有沒有可用的稅率來源，本次未查到，列為待確認（§十 #4）。
- 未確認前的最小做法：在退稅模組加一張 `C_PM_TaxRefund_Param`（ExportCompanyUID、TaxRate、TaxDivisor、EffectiveFrom、四個建立／修改欄位），建單時取 B/L Date 當天有效的一筆；退稅單仍把取到的值落地，所以參數表只是「建單時的查表來源」，改了不影響既有單。

---

## 五、改動設計

### 5.1 五層新增（照 §二-4 的步驟）

- **Models**：`models\TaxRefundModel.cs`、`TaxRefundPayableModel.cs`、`TaxRefundBatchModel.cs`、`TaxRefundComplexModel.cs`（清單頁 JOIN 用：帶 BOL_NO、BillOfLadingDate、ExportCompany 名稱、批次號）、條件項 `TaxRefundEntryModel.cs`；`enums\TaxRefundStatus.cs`、`TaxRefundBatchStatus.cs`。每個 Model 掛 `Table／DbTable` 兩個屬性並附 `*Collection` 類別 ✅。
- **InterfaceLayer**：`TaxRefund\ITaxRefundManager.cs`、`ITaxRefundRepository.cs`、`ITaxRefundParameterize.cs`；批次另一組三件。
- **BLL**：`TaxRefund\TaxRefundManager.cs`（業務規則都在這裡：建單與計算、狀態流、凍結檢查、批次操作）、`TaxRefundSearchParameters.cs`；`TaxRefundBatchManager.cs`。
- **DAL**：`TaxRefund\TaxRefundRepository.cs`（簡單 CRUD 走 `this.Maintain`，清單查詢手寫 SQL 以 Dapper 具名參數組條件，照 `CloseRepository.getConditions` 的樣式 ✅）、`TaxRefundBatchRepository.cs`。
- **DI.Agent**：`APObjectFactory.InitContainer()` 加三組 `RegisterRepository／RegisterManager／RegisterType`，加 `CreateTaxRefundManager()`、`CreateTaxRefundSearchParameters()`、`CreateTaxRefundBatchManager()`。凍結檢查若沿用 AP 關帳日（§七），`RegisterManager<ITaxRefundManager, TaxRefundManager>("CloseManager")` 以註冊名注入 ✅（寫法同第 77 行的 Non）。
- 四個 classic csproj 各加對應的 `<Compile Include>`；DI.Agent 沒有新檔則不用動 csproj。

### 5.2 頁籤與頁面

- **註冊點** ✅：`APMgmt.aspx` 第 1377 行（Bank Reconciliation 的 `</ext:Panel>`）之後、第 1380 行 `</ext:TabPanel>` 之前，加一段：

  ```
  <ext:Panel ID="TaxRefundPanel" Title="<div>Tax Refund</div>" Icon="Report" runat="server" Layout="BorderLayout" BodyBorder="0">
      <Loader ID="LoaderTaxRefund" runat="server" Mode="Frame" Url="~/Module/AccountsPayable/TaxRefundMgmt.aspx">
          <LoadMask ShowMask="true" />
      </Loader>
  </ext:Panel>
  ```

- **清單頁 `Module/AccountsPayable/TaxRefundMgmt.aspx(.cs)`**：照 `ChartOfAccountMgmt` 的版面與 DirectMethod 配置 ✅，code-behind 繼承 `AEP.PBSC.C.AP.Web.UI.PageBase`、`MasterPageFile="~/Layout/Layout_ExtNet.master"`，工廠改用 `APObjectFactory`。WebSite 專案新增頁面不需改任何專案檔 ✅（`APWebSite\CLAUDE.md`）。
  - 查詢列：**出口公司必選**（✅ Steve 2026-11-06：退稅由每間出口公司各自處理，是查詢的必填條件；選項就是 AP Company 下拉清單裡的 NBZH ( CAP-NB )、TJZHJ ( CAP-TJ )，來源 `DrKnowAll.GetCorporate()`，不提供 All）、BOL No、B/L Date 區間、狀態（多選）、批次號、預計退稅日區間。上傳退稅檔、登錄入帳等寫入動作也都在所選出口公司底下進行，檔案內的出口公司與所選不同時標示但不擋。
  - 互動雛型：`docs\雛型-退稅入帳登錄.html`（Artifact https://claude.ai/artifact/89zTXp2BQLMN5nGWq4rKqh），示範 Company 必選、多選上傳申報表（已可讀 Ellyn 真檔）、視窗列出檔案名稱／關連號／可退稅金額、使用者填實際退稅金額（依銀行入帳）、自動算差異與合計。雛型 2026-11-09 第 6 版已做成三層：第一層出口月份（展開看各次申報）、第三層 BOL 視窗（由上傳建立的列可再點「明細」看申報表逐列）；示意資料以 2026SUM 的批次日期與金額產生，上傳同批次號的申報表會更新既有 BOL，沒有的批次則依報關單號前 18 碼新建一列一張、依出口日期歸月；申報表沒有申報日時留「待填」；整批差異放在批次最後一張（Q3 不分攤）；匯入視窗顯示檔案的纳税人名称，與所選 Company 不像同一家時標示不擋。
  - **結果呈現三層（✅ Steve 2026-11-09，仿大胖子表 `2015-2024` 頁籤，§2.8）**：
    1. **第一層：出口月份彙總**（預設顯示，一個月一列，年底加合計列）：出口月份、出口金額（美元，來自 Phase 4 出口發票或 Phase 2 BOL 金額，Phase 3 決定來源）、應退稅額、已申報金額、已退稅額、未退稅額（＝應退−已退）、差異（＝實退−應退，含正負）、申報次數、最後申報日、最後實際退稅日、BOL 數與狀態分布（未申報／已申報待退／已退／差異待確認）。Ext.NET 用 GridPanel 加 `RowExpander` 或分組（GroupingSummary）實作。
    2. **第二層：該月的申報次**（展開一列出口月份看到）：第 N 次、申報日、批次號（申報年月＋批次，§2.6）、本月分到的申報金額、實際退稅日、實際退稅額、差異、該批次內屬於本月的 BOL 數。同一個批次會出現在多個出口月份底下，各顯示該月分到的金額，與 Excel 一致。
    3. **第三層：BOL 明細**（點申報次或月份進入，即原本的清單）：BOL No、B/L Date、出口公司、工廠數、工廠貨款、退稅率、應退稅額、預計退稅日、發票收齊日、批次號、申報日、實際退稅日、實際退稅額、差異、狀態、備註；再點單張 BOL 進 `TaxRefundEdit.aspx`。
    - 「出口月份」的定義 ◻：預設用 B/L Date 的月份（大胖子表各月頁籤與 Cover Sheet 都以 B/L 月份歸檔）；若使用者要用報關出口日期（申報表「出口日期」）歸月，建單時另存一欄即可（§十 #22）。
    - 三層的金額都從 `C_PM_TaxRefund`（BOL 層）往上加總，不另存月彙總表；第二層的「本月分到的申報金額」＝該批次內、出口月份＝本月的退稅單申報金額加總。
    - 查詢列加「年度」（預設當年）與「只看未結清月份」勾選；出口公司仍必選。
  - **底色規則（老闆原則 R3，§2.7）**，三層都套：(1) 未入帳且預計退稅日已過 → 整列延遲底色（AR Past Due 概念；第一層以該月任一 BOL 逾期即上色）；(2) 已入帳但實際退稅日晚於預計退稅日 → 日期欄底色；(3) |差異| 超過容許值 → 差異欄底色（雛型已有）。容許值與「超過幾天算延遲」做成參數，預設 1（幣別見 §十 #21）與 0 天。同一套規則交 Phase 3 在 Cover Sheet II 上呈現（§八）。
  - 工具列動作（多選後批次執行）：標記發票收齊、建立批次並加入、加入既有批次、登錄入帳、轉內銷、作廢、重算（僅草稿）。
- **明細頁 `TaxRefundEdit.aspx(.cs)`**：照 `PayableEdit.aspx` 三頁籤殼 ✅：Overview（退稅單欄位 + 工廠 Payable 明細格，可逐張填紙本到票日）、Comment（`CommentMgmt.aspx?btp=…&btu=…&ruid=…`）、Attachment（`AttachMgmt.aspx?btp=…&btu=…&ruid=…&df=…`）。`btp` 用本期新的 BelongToTypes 值（§六）。
- **批次頁**：可先不獨立成頁，以清單頁的 `Win4Batch` 視窗處理「建立批次／填申報日／登錄入帳」；批次清單用同一頁的第二個 GridPanel 或另一個 Tab。

### 5.3 申報操作流程（使用者看到的順序）

1. **建單（自動）**：Phase 2 寫入 `C_PM_BOL_Payable` 時，若該 BOL 有工廠型別 Payable，`TaxRefundManager.CreateFromBOL(bolUID)` 建立草稿退稅單並算好落地欄位。◻ 觸發點兩種：Phase 2 的 `WriteBOLMapping` 之後順帶呼叫（Importer 要多參照 BLL），或清單頁提供「依 B/L Date 區間補建」按鈕由使用者按（不動 Importer）。本文建議先做後者，Phase 2 定稿後再決定要不要接進 Importer。
2. **收齊發票**：使用者在明細頁逐張填工廠紙本到票日；全部有值時 BLL 自動把狀態推到 200 並寫 `InvoicesAllReceivedOn`。
3. **申報**：清單頁多選 200 的退稅單 → 建立批次（填申報日）→ 狀態 300，`DeclarationDate` 帶入。BLL 拒絕把非 200 的單加入批次。
4. **入帳**：對批次登錄實際退稅日，再逐單填實際退稅額（預設帶應退稅額，可改）→ 狀態 400，系統算差異，批次 `ReceivedAmount` 更新。**實務上第 2～4 步多半在收到款那天一起做**（§三-3）：同一畫面若該單還在 100／200，就一併提供到票日與申報日／批次欄位，BLL 依序推進。
5. **差異**：差異不為 0 的單只需按「確認差異」並可填備註（不過帳、不分原因，Q3）→ 500；差異金額供報表 X 欄。
6. **例外**：任何狀態可轉 900（不退稅轉內銷）或 0（作廢），都要填備註。

每一步都是 BLL 的一個方法（`MarkInvoiceReceived`、`AddToBatch`、`RegisterReceipt`、`SettleDifference`、`MarkNotRefundable`、`Void`），頁面只呼叫，不在 code-behind 寫規則。

---

## 六、備查文件管理

- **掛法** ✅：沿用 `PayableEdit` → `AttachMgmt` 的機制（§二-4），只需在 `TaxRefundEdit.aspx.cs` 設定 `_BelongToType` 為新值、`hfDefaultFolder` 為該值的列舉名稱。
- **新增 `BelongToTypes` 值**（◻）：接在 NonAP = 650 之後用 660；名稱隨下一點的掛點決定（掛退稅單則 `TaxRefund`，掛 BOL 則 `PM_BOL`）。注意：
  - 列舉定義在 sibling repo `AEP.Compulsion` ✅，repo `CLAUDE.md` 把它列為唯讀相依；改它要在 `Compulsion` repo 提交並重新發佈 `AEP.Compulsion.dll` 到 AP 站 `Bin\`，不是 AP 單邊可完成的改動。方案C §三 寫「新增一個 BelongToTypes 值即可」要補上這個前提。
  - Documentation Central 伺服器端要不要登記新的 Belong_To_Type 才能建資料夾樹，本次**未查到**（伺服器原始碼不在本次查證範圍，只看了 AP 站的 ClientAPI 用法）；列為待確認（§十 #9）。
- **附件掛在哪個 UID**（◻，§十 #9）：備查文件以 BOL 為單位，退稅單與 BOL 一對一，所以 `btu` 掛退稅單 UID 或 BOL UID 效果相同。建議掛 **BOL UID**（`BelongToTypes` 命名為 `PM_BOL` 之類），日後 Phase 3 或其他模組要看同一票的文件時不用經過退稅單。
- **兩類文件分資料夾**：出口報關文件、BOL 提單各一個子資料夾。`AttachMgmt` 的樹是從 Documentation Central `GetTree` 取回 ✅，上傳時的 `df` 參數只決定預設資料夾名；子資料夾如何預先建立（伺服器端是否會自動建 `df` 資料夾、能否再建第二層）未查到，實作時先以 `PayableEdit` 的實際行為試一次。
- **整包下載**：✅ `DocumentationCentral.ClientAPI.dll` 的字串表（以 `grep -a` 掃 `APWebSite\Bin\DocumentationCentral.ClientAPI.dll`）只有 `GetTree`、`GetFolders`、`GetFile`、`GetAttachments`、`DownloadData`、`DeleteAttachment` 六個方法名，沒有壓縮或批次下載；`AttachMgmt` 前端也只有單檔下載。◻ 待做：在 AP 端新增一個 handler（照 `App_Code/Handlers/` 的 `AbstractHttpHandler` 樣式），以 `GetAttachments(資料夾)` 列檔、`GetFile／DownloadData` 逐檔取回，用 .NET 4.6.2 內建的 `System.IO.Compression.ZipArchive` 串成一個 zip 回傳，檔名 `{BOL_NO}.zip`。是否本期做列為待決（§十 #10）。
- `_ResourceUID = 20F11FCC-7CCB-46FC-8005-6A09E31DE280` 這個常數 ✅ 在 AP 站 11 個檔案與 `InvoiceImporter` 兩個 DebitMemo agent 都寫死（以該 GUID 對 `D:\Source Code\AEP` 全部 `.cs／.aspx／.config／.sql` grep）；`APService.cs` 把它當 `comment.ResourceUID` 寫進 Comment Central（第 385、893、948 行），`DebitMemoInvoiceAgent_Asia.cs` 第 590 行的註解寫「此 UID 必需和 PayableEdit 的 _ResourceUID 一樣，否則在 UI 會無法查看該筆資料」。它在 Comment Central／Documentation Central 伺服器端代表哪個資源，本次未查（伺服器原始碼不在範圍）。本期沿用同一個值，列為待確認（§十 #17）。

---

## 七、月結凍結（BLL 層最小做法）

方案C §五 定調：AP 既有關帳只有前端檢查、對新表無效，凍結由本模組自行把關。

- **檢查位置**：`TaxRefundManager` 所有會寫入的方法（建單、重算、收齊、加入批次、入帳、差異、轉內銷、作廢、改備註以外的更新）開頭呼叫同一個私有方法 `CheckFrozen(exportCompanyUID, 會計歸屬日)`，被擋就回 `IActionResult` 失敗與訊息，不丟例外。頁面的 DirectMethod 只顯示訊息。這樣 TestConsole、未來的 API、排程任何繞過 UI 的路徑都一樣被擋。
- **會計歸屬日**：Q1 暫定 (b)（§三-1）：認列分錄＝申報日、入帳與差異分錄＝實際退稅日、沖回＝登錄日。使用者在收款後才補登申報資料（§三-3），所以歸屬日常早於登錄日，凍結檢查一律用歸屬日。申報日落在已關帳月時是擋下、還是改掛開放月，待會計定（§十 #19）。
- **關帳日來源**（◻，§十 #11）：
  - **沿用 `C_AP_Close`**：`CloseManager.GetLastestClosgingDate(exportCompanyUID)` ✅ 現成，出口公司在 AP 就是 PayBy 的 `Core_Group`，不用新表、不用新頁面。缺點是退稅的月結與 AP 應付的月結綁在同一條水位線，而邏輯檔第 1～2 列說大胖子表有自己的月／年截止日參數（Wendy 設定）。
  - **自建 `C_PM_Close`**（ExportCompanyUID、ClosingDate、四個建立／修改欄位）：結構照 `CloseModel` 抄，再加一個小頁面或在清單頁加「關帳」按鈕。多一張表、一個入口，但退稅可獨立結帳。
  - 兩者的 BLL 檢查寫法相同：`歸屬日 <= MAX(ClosingDate)` 就擋（與 AP 現行 `<=` 一致，關帳日當天也擋 ✅）。
- **不在本期**：反關帳、按期間（而非水位線）鎖定。週跨月的截止日參數 2026-11-09 改納入本期：週次規則已定為集團 CAP 週次，由 B 建會計月份對照表給報表用（分工總表 §2.10）；退稅的月結凍結仍用水位線，不讀它。

---

## 八、報表 R～X、GP 欄的來源（交 Phase 3 接線）

| 報表欄 | 來源表.欄位 | 性質 | 備註 |
|---|---|---|---|
| R 退稅率 | `C_PM_TaxRefund.TaxRate` | 建單落地 | |
| S 應退稅額 | `C_PM_TaxRefund.RefundAmountExpected` | 計算落地 | 層級見 §四-4 |
| T 預計退稅日 | `C_PM_TaxRefund.ExpectedRefundDate` | 計算落地 | 可為 NULL |
| U 申報日 | `C_PM_TaxRefund.DeclarationDate`（= 批次 `DeclarationDate`） | 人工 | |
| V 實際退稅日 | `C_PM_TaxRefund.ActualRefundDate` | 人工 | |
| W 實際退稅額 | `C_PM_TaxRefund.ActualRefundAmount` | 人工 | |
| X 退稅差異 | `C_PM_TaxRefund.DifferenceAmount` | 計算落地 | 文字備註在 `Remark` |
| （新）狀態 | `C_PM_TaxRefund.Status` | 狀態流 | 對應 `2015-2024` 表的三個狀態欄 |
| Y 工廠貨款 | `C_PM_TaxRefund.FactoryAmount`（快照）；明細為 `C_AP_Payable.Amount` 經 `C_PM_BOL_Payable` | AP 既有 | 報表用快照或即時加總，Phase 3 決定 |
| Z 出口起算付款日 | `C_PM_TaxRefund.PaymentDueDate` | 計算落地 | 公式待確認（§四-4） |
| AE GP ¥ | `G − N + S − Y` | Phase 3 計算 | G 來自 Phase 4 出口發票匯入；N 收匯手續費落點未定（方案C §八 #8）；本期只供應 S |
| AF GP % | `AE ÷ G`，B 欄為 HKTYH 或 SGMV 時 | Phase 3 計算 | 同上 |

大胖子表 `2015-2024` 頁籤（申報歷程）由本期 Search 頁的三層呈現承接（§2.8、§5.2），Phase 3 不必另做這張報表；若 Cover Sheet II 要放月份彙總，直接用同一個彙總查詢。

老闆原則 R3、R4（§2.7）在報表端的要求：Cover Sheet II 的退稅欄位要套 §5.2 的底色規則（延遲、差異），且**欄位要依使用權限區分**，不同使用者看到的欄位不同；兩項都由 Phase 3 實作，本期提供欄位與狀態。

報表以 BOL 為列時，R～X 可直接 JOIN `C_PM_BOL` ↔ `C_PM_TaxRefund`；若 Phase 3 要還原 Excel 的「CAP# × 工廠」一列一筆，S 欄要用 `C_PM_TaxRefund_Payable.RefundAmount`（做法 B 且 Payable 層計算時才有）。

---

## 九、驗收條件

1. **R～X 欄位與 Excel 大胖子表逐週比對一致**：取 2024 年 JAN～JUL 工作表，以 B/L Date 分週，對每一張 BOL 比對 R、S、T、U、V、W、X。S 與 X 在 Payable 層計算時要求分毫一致；BOL 層計算時容差為 0.005 × 工廠數。T 的比對以 §四-4 裁定的公式為準，Excel 為 `#N/A` 的列系統端須為 NULL 並有警示。
2. 每張有工廠 Payable 的 BOL 有且只有一張非作廢退稅單；沒有工廠 Payable 的 BOL（純海運費、關稅等）不產生退稅單；預付／借款不產生退稅單。
3. 建單後修改退稅率參數、工廠付款條件，既有退稅單的 `TaxRate`、`RefundAmountExpected`、`PaymentTermDueDays`、`PaymentDueDate`、`ExpectedRefundDate` 不變；重新查詢數值相同。
4. 狀態流：不可跳狀態；未收齊發票的單無法加入批次；每張 300 以上的單都有批次；入帳後差異自動計算且等於 W − S。
5. 備查文件：在退稅單（或 BOL）的 Attachment 頁籤可上傳、瀏覽、單檔下載，資料夾樹正確顯示兩類文件；若整包下載列入本期，下載的 zip 內容與樹上檔案一致。
6. 凍結：對已關帳月份的任何寫入在 BLL 被擋（以 `TestConsole` 直接呼叫 `TaxRefundManager` 驗證，不經網頁）；未關帳月份不受影響。
7. 對 AP 既有功能零行為變更：不改 `C_AP_*` schema，Payable、Payment、Non、關帳、報表的既有操作結果與改動前相同。
8. 分錄：狀態 300 產生認列分錄（借 應收出口退稅／貸 會計指定科目，金額＝應退稅額）、狀態 400 產生入帳分錄（借 出口公司指定銀行科目／貸 應收出口退稅，金額＝實際退稅額）；一次補登（§三-3）與分三次操作產生的分錄完全相同。差異不產生任何分錄、不要求原因（Q3）。條件項（Q2 補答後納入）：匯出檔案格式與目的系統符合會計指定。

---

## 十、本期待決事項

| # | 議題 | 需要誰 | 預設／處理方式（2026-11-08） |
|---|---|---|---|
| 1 | Q1 暫定 (b) 申報時認列（Steve 2026-11-06）。待會計補：「借 應收出口退稅」實際在哪個時點做、貸方科目；各出口公司的指定銀行科目清單（NB＝中國銀行） | 會計 | 問會計 |
| 2 | Q2 會計已答「要」入出口公司會計系統、收款貸方＝應收出口退稅。待補：哪一套系統、進法（手工／檔案／介接）、認列分錄的借貸科目 | 會計 + 使用者 | 問會計＋使用者 |
| 3 | Q3 會計已答「差異科目不紀錄、不處理，只記在胖子表」。待補：整筆不退稅轉內銷時已認列的應收出口退稅要不要沖回；認列金額用應退稅額還是申報金額（§三-2） | 會計 | 問會計 |
| 4 | 退稅率與 1.13 分母的維護方式：PBSC 端有無可讀的稅率來源，或在本模組建參數表（§四-7） | 業務 + 技術 | **預設**：本模組自建參數表（PBSC 端查無可讀稅率來源） |
| 5 | 預計退稅日基準：Excel Z 欄公式 vs AP `C_AP_Payable.DueDate`（兩者不同，§四-4）；90 天的依據 | 業務（使用者） | 問 Sarah。預設：Excel Z 欄規則（B/L Date + 付款條件天數 + 3）+ 90，建單時落地快照。另 Recap 寫「申報後 7 個工作天內退稅」，可作申報後的第二個預計日（申報日 + 7 工作天）供 R3 延遲判斷，與 T 欄不同層次 |
| 6 | 應退稅額在 BOL 層算或 Payable 層算再加總（影響驗收容差，§四-4） | 業務 + 技術 | **預設**：Payable 層逐列算再加總（= Excel S 欄逐列四捨五入的做法） |
| 7 | 多對多對照：沿用 `C_PM_BOL_Payable`（做法 A）或自建 `C_PM_TaxRefund_Payable`（做法 B，§四-2） | 技術 | **預設**：做法 B（自建 `C_PM_TaxRefund_Payable`，本文已依此撰寫） |
| 8 | 退稅單幣別是否一律 RMB；工廠 Payable 幣別非 RMB 時如何處理 | 業務 | **預設**：一律 RMB；工廠 Payable 幣別非 RMB 時擋下並記錄，不自動換算 |
| 9 | 附件：新 `BelongToTypes` 值要改 `AEP.Compulsion` 並重發 DLL；Documentation Central 伺服器端是否要登記；附件掛 BOL UID 或退稅單 UID（§六） | 技術 | **預設**：新增 `BelongToTypes` 值（改 `AEP.Compulsion` 並重發 DLL）、附件掛 BOL UID（§六建議）；Documentation Central 伺服器端是否要登記列為實作時查證 |
| 10 | 整包下載是否本期做（AP 端自行打包 zip，§六） | 業務 + 技術 | **預設**：本期不做；Sarah 可提 |
| 11 | 關帳日來源：沿用 `C_AP_Close` 或自建 `C_PM_Close`（§七） | 會計 + 技術 | **預設**：自建 `C_PM_Close`（方案C §五：凍結由本模組自行負責） |
| 12 | 「不退稅轉內銷」的處理：只改狀態，或連動沖回已認列的應收（= #3 第一問） | 會計 | 問會計（= #3 第一問） |
| 13 | 新模組檔案放 AP 五層專案內或獨立專案（= 交接摘要 §4「新模組專案骨架」） | 技術（Phase 2 一併裁定） | **預設**：依 Phase 2 骨架（新模組放 AP 五層專案內、各層加 `PM` 子資料夾）；Phase 2 定稿時一併確認 |
| 14 | 申報撤回、入帳更正的回退規則（300 → 200、400 → 300 是否允許、誰能做） | 業務 | 問 Sarah。預設：允許 300→200、400→300，限 AP Bookkeeper 角色，留稽核欄 |
| 15 | 資料表前綴 `C_PM_`（= Phase 2 §八 #1） | 技術 | **預設定案**：`C_PM_`（同 Phase 2 #1） |
| 16 | 歷史資料：2024 年 Excel 已有的退稅紀錄（U～W）要不要匯入系統 | 業務 | 問 Sarah。預設：不匯入，Excel 保留查閱 |
| 17 | `_ResourceUID` 常數在 Comment Central／Documentation Central 代表的資源，退稅是否要另一個值 | 技術 | **預設**：沿用同一個值（§六）；伺服器端代表的資源列為實作時查證 |
| 18 | 建單觸發點：接進 Phase 2 的 Importer 寫入，或清單頁手動補建（§五-3 第 1 步） | 技術 + 排程 | **預設**：先做清單頁「依 B/L Date 區間補建」按鈕（§五-3 建議）；Phase 2 定稿後再決定接進 Importer |
| 19 | 補登時認列分錄的歸屬日落在已關帳月：擋下不准補、或改掛登錄日所在的開放月（§三-3、§七） | 會計 | 問會計 |
| 20 | 申報批次（申報年月＋批次）與 BOL 的對應：出口明細的报关单号在 PBSC 端對到哪張表、怎麼回到 BOL；BOL 層的實際退稅額是否由批次明細加總回填（§2.6） | 技術 + 業務（Ellyn） | **已定方向（2026-11-09）**：`B_Customs_Declaration_Summary.CustomNO`（Steve 確認即報關單號）→`BOLNO`→`PO_BOL.BOL_NO`，比對取申報表报关单号前 18 碼。剩餘：`CustomNO` 填寫完整度 Dev 看不出來（11/09 只有 24 筆測試資料），要用正式站版腳本跑；`CustomNO` 多半等於預錄單號、E 開頭格式對不到申報表，兩點要在正式站驗證；NBZH／TJZHJ 在 PBSC 的出口公司代碼待確認（TJZHJ≠TJZYJ-E，Steve 11/09）；BOL 層實際退稅額預設由批次明細加總回填，待 Ellyn 確認 |
| 21 | 差異容許值的幣別：老闆原則 R2 說 1 美元，退稅額是人民幣（§2.7）。換成人民幣用哪個匯率、哪一天；或直接定一個人民幣金額 | 業務（Sarah／Ellyn） | 問 Sarah。預設：參數存人民幣金額，初值以 1 美元按當月匯率換算後取整（如 7），不每日浮動 |
| 22 | Search 頁第一層「出口月份」用 B/L Date 月份還是報關出口日期月份歸月（§2.8、§5.2） | 業務（Sarah／Ellyn） | **預設**：B/L Date 月份（與大胖子表各月頁籤、Cover Sheet 歸檔一致）；建單時另存報關出口日期供切換 |

---

## 十一、與其他 Phase 的關聯

- **Phase 2（BOL 資訊導入）**：本期的退稅單以 `C_PM_BOL.UID` 為鍵、工廠 Payable 清單來自 `C_PM_BOL_Payable`；Phase 2 的回補範圍決定本期能建出多少歷史退稅單。待決 #13、#15、#18 與 Phase 2 共用。
- **Phase 3（大胖子報表）**：R～X、狀態、Z 欄直接讀本期的表（§八）；老闆原則 R3 底色、R4 欄位權限、R5 Cover Sheet 誤差（§2.7）都落在 Phase 3；GP／GP% 由 Phase 3 計算，但 G、N 兩個輸入分別依賴 Phase 4 與方案C §八 #8，本期無法補齊。
- **Phase 4（出口發票匯入／SGMV）**：G 欄（出口文件金額）是 GP 的輸入之一；時序圖底部的「出口文件金額 = (工廠貨款 − 應退稅額) × 1.01」顯示 G 與 S 互相牽動，Phase 4 匯入出口發票時若要反算或驗證金額，可讀本期的 `RefundAmountExpected`。
- **Phase 1（預付／借款）**：預付列不產生退稅單（§二-1）；Phase 1 的預付款沖銷發生在工廠 Payable 層，不影響本期以 Payable 金額加總的 `FactoryAmount`，但若 Phase 1 把預付款做成負向 Payable 掛在同一張 BOL 下，`C_PM_BOL_Payable` 的工廠型別篩選要把它排除（本期建單時以 `PayableType` 或 `Amount > 0` 再篩一次，規則等 Phase 1 定稿）。
- **跨期（會計清單）**：Q1 口頭回覆並暫定 (b)（§三-1）；Q2、Q3 會計已在退稅清單上回覆（§三-2）；還缺 Q2 的系統與進法、認列分錄科目，以及 Q3 的轉內銷沖回與認列金額基準。
