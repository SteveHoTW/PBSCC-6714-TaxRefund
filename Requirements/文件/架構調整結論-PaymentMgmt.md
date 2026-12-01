# Payment Mgmt 架構調整結論（工作筆記）

> 最後修訂:2026-11-18 10:10（UTC+8）

- 用途：主 session 自用的結論清單，2026-11-12 與 Steve 討論的架構調整。2026-11-13 已依本檔改寫分工總表與工作包 A、B、D（改版前的三份備份在 `D:\Claude Cowork\BQL\Payment Mgmt\docs\PBSCC-6709\_改版前_20261113\`；工作包 B 改寫前沒有備份）。2026-11-16 已依本檔與欄位 10 點討論改寫工作包 C、E（Will 的包；改版前備份在 `D:\Claude Cowork\BQL\Payment Mgmt\docs\PBSCC-6709\_改版前_20261116\`），分工總表新增 §2.11（Z 欄算法）。程式分支與 DEV 資料庫都還沒動。
- 主票 PBSCC-6709；子票 A=6710、B=6711、C=6712（Will）、D=6713、E=6714（Will）、協調=6715。
- 標示：〔定〕＝Steve 明確決定或同意；〔建議〕＝我提出、Steve 尚未確認；〔查證〕＝讀程式或資料確認；〔代理〕＝搜尋代理讀程式回報、我沒有逐行複核；〔推導〕＝未直接驗證。
- 本文只寫現行結論；討論過程中被推翻的寫法與我的誤判放附錄。

## 1. 大方向

1. 〔定〕大胖子表（C）與退稅（E）做在 PBSC，不做在 AP。
2. 〔定〕C 的前端與 token 照 Shipment Mgmt 的做法。
3. 〔定〕大胖子表 A～F 欄（CAP#、Trading Co.、PO#、Fac.、E、B/L Date）從 PBSC 取；其他欄位照原本概念從 AP 抓。PBSC 的資料透過 PBSC Web API 取。
4. 〔定〕AP 不存 BOL 屬性，也不建 BOL 對照表。BOL 與 Payable 的關係用 AP 既有的匯入歷史 `C_AP_Payable_Import_History`（PBSC 發票號 `SourceFromID` → `PayableUID`）。
5. 〔定〕AP 端 API 由 Will 負責，放在 C 包。
   - 〔查證〕AP API 已經存在：`http://54.219.79.193:9801/swagger/index.html`，專案 `PBSC.CapBarbell.Web.API.C.AP`，原始碼 `D:\Source Code\WEB\PBSC.CapBarbell.Web.API\PBSC.CapBarbell.Web.API.C.AP\netcoreapp3.1\`（方案 `PBSC.CapBarbell.Web.API.C.AccountingPayable.sln`，.NET Core 3.1）。C 是在這個既有 API 加端點，不新建專案。
   - 〔查證〕驗證與 PBSC Web API 相同：header 帶 `token`，由共用的 `PBSC.CapBarbell.Web.API.Core\...\AuthenticationFilter.cs` 檢查；不帶回 401〔實測〕。
   - 〔查證〕既有端點 `GET /Payment/info?capno=`、`POST /Payment/infos` 就是用匯入歷史找 Payable 再接付款資料（`PaymentRepository.cs:42-50`，條件 `ImportType = 'Duty'`、`SourceFromName = CAP#`）。
   - 〔查證〕`appsettings.json` 同時有 `CAP.PBSC`（capbarbell）與 `CAP.AP`（AEP）兩條連線。
   - 端點規格實作時 Will 再與 Steve 溝通；API 與 D 的先後也在那時談〔定〕。
6. 〔定〕E 不抓 AP 的資料，只用 PBSC 的發票資料。AP API 只有 C 使用。
7. 〔定〕會計月份表建在 PBSC 資料庫（CAPBARBELL），先不提供 UI 設定。
   - 〔定〕設定會計月份資料是獨立的事，不管目前有沒有功能用到都會做，日後要套用時可以直接取得（Steve 2026-11-12）。它不依附於大胖子表的月份選單。
   - 〔定〕大胖子表不做「會計月份選單」：參考畫面沒有；2026-11-16 列給 Steve 看的工作包 C 改法清單寫「拿掉」，Steve 同意。表仍照建。
8. 〔定〕跨包檔案衝突用 git 處理：各包上線分支 `release/<子票號>` 從 main 開、只帶自己的 commit；後上的把 main 合進自己的分支時解衝突。
9. 〔定〕權限各自記在各自的工作包；開發階段提醒 PG 上線前要設定（會計人員要有 PBSC 帳號與角色才能用大胖子表、退稅）。

## 2. 各包的變動

### A（PBSCC-6710）

- 程式不用改，13 個 Todo 照舊。
- 〔定〕AP 報表（Aging、APSummary、InvoicePaid）排除沖銷單照 A 包 T8 改原本的程式邏輯，與 AP API 無關。
- 與 C、E 的共用檔案問題消失（C、E 不在 AP 站台了）；與 D 仍共用付款畫面等檔案，衝突交給 git。
- 大胖子表這邊：沖銷單不是從 PBSC 發票匯入、沒有匯入歷史，API 用發票號找 Payable 時撈不到〔推導〕。API 規格要註明：Y、AC 的付款金額取該 Payable 的付款明細，不取付款單總額（付款單可能同時含發票與沖銷單，實付是淨額）。

### B（PBSCC-6711）

- 〔定〕只剩會計月份表 `C_PM_AccountingPeriod`（原 T7）：建在 CAPBARBELL、資料腳本寫入、不做 UI。欄位與檢查規則照分工總表 §2.10。
- 〔定〕不做：`C_PM_BOL`、`C_PM_BOL_Payable`（T1）、週次類別（T2）、`WriteBOLMapping` 與資料存取（T3）、工廠發票匯入接線（T4）、歷史回補（T5）、對帳（T6，改由工作包 C 的 T10 對 2026 DJCP 大胖子表驗收）。
- 要退掉的已完成工作〔查證 2026-11-12 git〕：
  - B 的 commit 已經在整合分支 `feature/PBSCB-XXXX`（`D:\Source Code\AEP\InvoiceImporter`，HEAD 8dd33e5，含 T1～T5 與改票號共 6 個以上 commit），D 的分支 `PBSCB-XXXX-D` 也已把它合進去。main（636d576）沒有。
  - 程式：`FactoryInvoiceAgent.cs:341-342`、`:438-439` 呼叫 `WriteBOLMapping` 的兩處；`PMBOLContext.cs`、`PMBOLSourceContext.cs`、`BOLMappingBackfillAgent.cs`、`BOLWeekCalculator`、ManualVersion 的回補入口。
  - DEV 的 AEP 庫：`C_PM_BOL`、`C_PM_BOL_Payable` 兩張表與回補資料；`C_PM_AccountingPeriod` 與 16 個月資料要改建到 CAPBARBELL。
- B 不再是其他包的前提。

### D（PBSCC-6713）

D 的目的：把出口發票匯進 AP，讓會計人員像做出口公司的帳一樣操作（用 AP 現有的 Payable、付款畫面）；順便讓大胖子表有資料來源。這個目的不變。

- 不變：SGMV 基礎資料（T1）、出口發票匯入（T3、T4）、SGMV 科目與付款銀行帳戶（T7）、SOP（T9）。
- 〔定〕拿掉：
  - Factory Payment Info 頁籤與 `C_PM_PayableExt`。AB「货款預計支付日期」＝AP 的 Due Date，不用輸入。
  - FX Receipt 頁籤與 `C_PM_FXReceipt`。出口公司的應收＝SGMV 在 AP 的應付：M 收汇日期＝SGMV 那筆 Payment 的付款日；N 收汇手续费用 PBSC 參數（目前 20），每筆匯款記一次、記在該筆匯款第一列（Steve 2026-11-13）；O 收汇金额在報表算（Excel 公式 `=IF(M="","",G−N)`）。
  - T8（出口發票 Payable 寫 BOL 對照）。D 的匯入本來就寫匯入歷史，`SourceFromID` = PBSC 發票號、`ImportType = 'Export'`〔查證 `ExportInvoiceAgent_Asia.cs:269`、`AbstractInvoiceAgent.cs:24-38`〕。
- 〔定〕付款不加手續費欄位（Steve 2026-11-16）：N 用參數（Steve 2026-11-13，Fizz 會議紀錄第 97 行）；AD 照 Fizz 會議紀錄第 90 行「AD 目前銀行免手續費也可預設隱藏」比照 H、I、L、P、Q 這一期不取資料；2024、2026 年大胖子表 AD 欄都沒有手續費〔查證〕。原本 11/12 定的「付款畫面加手續費欄位、一筆付款一個值」因此取消，工作包 D 的 T5 只剩退程式、T6 取消。
  - 日後銀行開始收費、要顯示 AD 時再評估；當時的設計（一筆付款一個欄位、不產生分錄）記在工作包 D 的附錄。
- T2 建表：四張變成一張或兩張。
  - 〔建議〕`C_PM_ExportInvoiceFactory` 保留：AP 的 Payable 明細只有 RMB 金額，工廠只在可被使用者改的 `Remark` 文字裡，USD 金額與每列匯率都沒存〔查證 `ExportInvoiceAgent_Asia.cs:361-422`〕。
  - `C_PM_ExportInvoiceExt`：G＝`C_AP_Payable.Amount`、J＝`TargetExchangeRate`、H 合計＝工廠表加總；~~只剩 I、K、L 沒有替代來源，留不留看 CheckList 第 13 項。~~〔定，2026-11-17 改〕取消，不建；T2 只留 `C_PM_ExportInvoiceFactory` 一張（Steve 2026-11-17）。理由：G、J 與 Payable 重複，AG 不實作，H、I、K、L 這一期不取資料。細節在工作包 D §2.3。
- T4 可能要改一行：出口發票 Payable 的 `InvoiceDate` 改回出口發票日（給 AG 用）。原本設成 B/L Date 是因為報表要從 AP 拿 B/L Date，現在不成立。連帶影響（到期日是否用 `InvoiceDate` 算）改工作包時查。
- T5（AP 五層新增實體）：頁籤拿掉後，延伸表在 AP 沒有畫面顯示；Importer 用自己的資料存取寫入、API 自己寫查詢，都不經過五層。除非第 13 項決定在 AP 做人工欄位輸入畫面，否則不用做〔推導〕。D 不改 Payment 實體。〔2026-11-17〕延伸表已取消（見上方 T2），這裡的「除非」不再成立。
- T6：整個拿掉（付款手續費欄位也不做）。
- 分支：`PBSCB-XXXX-D` 已合進 B 的 commit，`release/PBSCC-6713`（含舊 T5、T6）要從 main 重建。

### C（PBSCC-6712，Will）

- Todo 對照（〔建議〕，改寫工作包時確認）：

| 原 Todo | 新架構 |
|---|---|
| T1 AP 方案新建報表 WebAPI | 改成在既有 AP API（`PBSC.CapBarbell.Web.API.C.AP`）加端點 |
| T2、T3 AP 按鈕＋兩段 token | 拿掉，照 Shipment Mgmt |
| T4 Report 域查詢 | 拆兩段：PBSC 查 BOL 與發票號；AP API 用匯入歷史找 Payable，回 AP 欄位 |
| T5 明細、合計、篩選、匯出 | 留，後端放 PBSC Web API |
| T6 欄位依角色顯示 | 留，改用 PBSC 角色 |
| T7 React 報表站 | 照 Shipment Mgmt |
| T8 對 Excel 驗收 | 留；B 的 T6 對帳併進來 |
| T9 接 E | 同在 PBSC，直接讀 E 的表 |
| T10 會計月份選單 | 直接讀 CAPBARBELL 的會計月份表 |
| T11 接 D 的資料、算 GP | D 的資料經 AP API；分攤與 GP 仍由 C 算 |

- 查法：PBSC 依條件查出 BOL 與底下的發票號 → 傳發票號給 AP API → API 用匯入歷史（`SourceFromID` + `ImportType`，`Status = 1`）找 Payable，回 Payable、付款、D 的延伸資料。
- **查詢條件以參考畫面為準，不自己加減**（2026-11-12 Steve 指正）。參考畫面 `D:\Claude Cowork\BQL\Payment Mgmt\Accouting_Payment_Sheet_week_date_toggle_fixed 1.html`〔查證，讀 HTML 第 273-364、379-381、479-508 行〕：
  - P Hierarchy（下拉，預設 ALL，旁有 × 與 +）
  - C Hierarchy（同上）
  - SCMS（下拉：ALL、HKTYH、SGMV；示範程式拿它比對 Trading Co.）
  - Date Field（下拉，10 個）：B/L Date、Remittance Date、Date of Receipt、Payment Date、Export Invoice(RMB) Check、Estimate Date of payment Date、Actual Date of payment Date、Tax Refund Application Date、Estmiate Refund Date、Actual Refund Date
  - Week／Date 切換 + From、To：Week 模式選年與週，Date 模式選日期
  - Search Field（下拉：ALL、CAP#、Factory、PO#）+ Keyword
  - GO；另有重新整理與匯出
  - 畫面上沒有：付款狀態篩選、會計月份選單。前者是我在覆盤時自己舉的例子，作廢；後者是現行工作包 C T10／分工總表 §2.10 的內容，與參考畫面不一致，改寫工作包 C 時要問 Steve。
  - 示範程式的篩選只接了 SCMS、Week（比對資料的 Week 欄）、Keyword；Date Field 與 Date 模式沒有接上。
- 對 API 的含意〔推導，依欄位對照表的網頁 key〕：Date Field 的 10 個日期裡，Remittance Date（M）、Export Invoice(RMB) Check（AG）、Estimate Date of payment Date（AB）、Actual Date of payment Date（AC）的資料在 AP。Payment Date 的 key 是 `Payment_Date`，對到 Z 欄「出口起算付款日」，在 PBSC 計算，不是 AP 的付款日（我先前把它算成 AP 的，2026-11-12 更正，CheckList #14 已同步改）。選這些日期查詢時，要由 AP API 依日期區間找出符合的發票號，PBSC 再對回 BOL。
- 預付列：來源是 A 包在 AP 建的預付款與沖銷單（預付款 Payable、沖銷單 `SourcePayableUID`），報表要包含。〔定〕2026-11-18 Steve 定這一期列入（待確認 CheckList 第 32 項），做法在工作包 C T11。我一度寫「使用者放上去只是為了好找，系統可能不需要」，Steve 指正（2026-11-12），已作廢。預付列的金額、退稅（會議紀錄 56～59 行：預付不退稅、出貨後沖貨款）怎麼呈現，改寫工作包 C 時對照 A 的資料結構再定。
- 黃底列〔查證，讀 Excel 底色〕：2026 DJCP A 欄黃底 30 列、2024 NBCP 37 列，都是只有 G、沒有 Y（GP = G）的列。2026 的種類：出口公司 claim（CLAIM DJCP，已對到 CR-EXPORT）、DJCP 月份船后调整配對、NBCP-S 訂單列與其船后、ADD 加收費用（例 CA38-067「ADD DSDF TD37-176货代费」200）。2024 另有「利润」（TDW 列）、「ADD NBCP TD…」、-SHT 短裝單。查證結果〔2026-11-12 正式站，腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\已完成\查證_黃底列來源_正式站.sql`〕：ADD 加收對到 DR-EXPORT（CA38-067 的 200 = 發票 1404957「ADD DSDF DJCP TD37-176」），和出口公司 claim 同一類：只有 CR／DR-EXPORT、沒有 CR／DR-FACTORY。NBCP-S 訂單列（HCH38-112 60.03、HCH38-114 380.19、HCH38-126-1 610）與 DJCP 月份船后调整配對（CA38-103 ±24,170.69、CA38-228 ±6,124.44、IL38-265 ±3,952.51）在 PBSC 找不到對應發票，已加進 CheckList 第 20 項問使用者。
- 轉艙列：PBSC 有現成 SP `CAP_GET_WEN_DATA_BY_EXPORT_TAX_RETURN_TJDC_SP_BY_WMS`（PBSCB-4695/4706/4707，文中退稅匯入用），由 DC 出口的 TJDC 工廠 PO 經 EORDER_HEADER、Ship_Packaging_InventoryPallet 找原進倉 PO，取原進倉工廠發票單價 × 出貨數量，回傳「原 CAP#:工廠:金額」〔讀程式〕。查證〔2026-11-12 正式站，腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\已完成\查證_轉艙列對TJDC退稅SP_正式站.sql`，第三次執行才跑完：第一次拆字串段數寫錯、第二次 dbo.GetKeyListTable 每段只收 50 字截掉金額、第三次同視窗殘留舊暫存表〕：SP 回傳「原進倉 CAP#:原進倉 PO:工廠:金額」，就是 Excel 轉艙列的 D、E、Y。6 個 CAP# 的 Excel 轉艙列共 13 列，12 列金額完全相同（含 HCH38-142 的 TJ37-032 5,100、TJ37-038 12,400；HCH38-061 的 TJ37-066／HBXX 15,420；HCH38-089 的 TJ37-038 兩段合計 28,742.07），1 列不同：HCH38-089 的 TJ37-032，Excel 47,850、SP 33,450，差 14,400。追查〔2026-11-12 正式站，腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\已完成\查證_轉艙HCH38-089差額_正式站.sql`〕：Excel 是對的。TJ37-032 的原進倉 PO FJZD-25-D5833TJ-TJW1 供貨給 HCH38-089 的兩張 TJDC 出貨單：TX26252073 出 FLR-CH18LDCR6-WH 100 × 151 = 15,100、TX26252069 出 FLR-CH2412MWLD5-RUOK 100 × 144 = 14,400；四段合計 15,100 + 14,400 + 12,400 + 5,950 = 47,850 = Excel。SP 少算 14,400 是 SP 本身的問題〔讀程式推導〕：第 296 行用 `SELECT TOP 1 POItemQtyList FROM @T4Header WHERE PO_NO = @PO_NO` 取出貨品項，同一個原進倉 PO 對到兩張出貨單時，兩次都拿到同一張出貨單的品項，另一張的品項對不上，算成 0.00；第 462 行 FETCH 也把品項清單放進 @ItemQtyList 而不是 @POItemQtyList（程式旁有註解「Why Not refresh by Cursor ?」）。這支 SP 也是文中退稅匯入在用的（CAP_GET_WEN_DATA_BY_EXPORT_FACTORY、CAP_GET_WEN_DATA_BY_EXPORT_TAX_RETURN_TJDC），同樣情況下退稅資料也會少算〔推導〕。其他 CAP# 的 0.00 段（CA38-072-1、HCH38-061）合計都和 Excel 一致，沒有少算。每個 CAP# 呼叫一次約 5～11 秒。AA～AC 可用回傳的原進倉 CAP# + 工廠去 AP 找當時的工廠 Payable 取日期〔推導〕。
- 報表一列仍是「一張 BOL × 一張工廠 Payable」；〔定〕顯示時依 CAP# + 工廠合併成一列，和 Excel 一致（Steve 2026-11-12）。AP 的工廠 Payable 以「付款公司 + 工廠 + CAP# + PO Marks」為一張〔查證 `AEPContext.GetPayable` 第 452 行〕，所以一列可能對到多張 Payable，金額加總；合併後 AB、AC 的日期規則併進 CheckList 第 15 項。
- 週次：用 PBSC 現成的 `dbo.fn_getYearWeekNo`、`dbo.fn_getFirstDateByYearWeekNo`（`D:\Source Code\~SQL\Function\`）與 PBSC.CAP.WebApi 的 `DateService`、`/Date/*` 端點〔查證 分工總表 §2.5：B 包在 DEV 逐日比對 4,018 天零差異；其餘〔代理〕〕。
  - Shipment Mgmt 的 ETD、BOL Date 篩選 To 端用 `<=` 下一個週六，會多包含下一週第一天；大胖子表的 B/L Date 都是週六，照抄會多撈一週，C 要用 `<`〔代理〕。
  - `DateService.cs:419-441` 有一份沒在用的 C# 改寫版，2/1 是週日的年份會算錯，不要照抄〔代理〕。
- Z「出口起算付款日」在 PBSC 算（Steve 2026-11-17 更正：Z 嚴格來說要等 Fizz 跟使用者確認才定案）。
  - 〔定〕AP 發票的 Due Date 算法不改。
  - 〔定〕大目標：PBSC 付款條件 = AP 付款條件；Z 的付款天數取 PBSC 的付款條件（分工總表 §2.11）。
  - 〔待 CheckList #30〕大胖子表自己的規則（週六起算、+3、60 用 56）要不要保留，請 Fizz 確認原因再決定；保留的話在 PBSC 取大胖子表資料的邏輯裡處理。定案前 C、E 照 Excel 現行算法暫做。
  - Excel 算法〔查證 2026-11-10 對正式站資料〕：B/L Date 所在 CAP 週的週六 + 付款天數 + 3；付款天數取 Excel「工廠付款條件」工作表（B/L 60 填 56）。
  - C、E 共用同一份 Z 計算（E 的預計退稅日 = Z + 90）。
- 欄位來源：

| 欄 | 來源 |
|---|---|
| A～F | PBSC |
| G、J | AP：D 匯入的出口發票 Payable（`Amount`、`TargetExchangeRate`） |
| 工廠別金額 | AP：D 的 `C_PM_ExportInvoiceFactory` |
| H、AG | H 這一期不取資料；AG 不實作〔2026-11-17 改：原本這三列合成一列，來源寫「Payable 與延伸表」，延伸表已取消〕 |
| I、K、L、P、Q | I、L、P、Q 這一期不取資料（2026-11-13 定）；K 待 CheckList 第 13 項 |
| M | AP：SGMV 的 Payment 付款日 |
| N | PBSC 參數（目前 20），每筆匯款記一次 |
| O | 報表算 G − N |
| R～X、AA | E（PBSC） |
| Y、AC | AP：工廠 Payable 與付款明細 |
| Z | 報表照 Excel 邏輯算 |
| AB | AP Due Date |
| AD | 這一期不取資料，預設隱藏、顯示空白 |
| AE、AF（GP） | C 算 |

- ~~仍待決（原本就有）：Y 欄納入哪些狀態的工廠 Payable（Phase 3 待決 #4，等 Sarah；原預設只算 Approved）。~~ 〔定〕2026-11-16：Y 算所有有效狀態的工廠 Payable（`Status > 0`，含 Draft、AP Reviewed、Approved 等，排除 Void、Reject）；依據 CheckList 第 24 項——Excel Y 不分狀態，用這個條件 1,878 組中 1,840 組相同，只算 Approved 會少 249 張。

### E（PBSCC-6714，Will）

- 〔定〕搬到 PBSC。Will 已在 DEV 的 AP 做了 Tax Refund 頁籤（不在我們 git 的任何分支）。
- 〔定〕不抓 AP 的資料、不呼叫 AP API。工廠貨款用 PBSC 的工廠發票按 BOL 算。
  - 〔查證〕一張工廠發票只屬於一張 BOL：`PO_INVOICE_HEADER.BOL_NO` 是表頭欄位（`PBSCContext.cs:314-315`）。原設計的「共用 Payable」是 AP 匯入時依 CAP#＋PO Marks 併單造成的（`FactoryInvoiceAgent.cs:143`、`:361-411`），PBSC 這邊不存在；`HasSharedPayable`、`SharedBOLCount` 與「共用 Payable 怎麼分攤」的待決可以拿掉。
  - 〔查證〕金額算法 PBSC 可以照算：逐列 ROUND(QUANTITY × UNIT_AMT × 表頭 `Ref_Exchange_Rate`, 2) 加總（`PBSCContext.cs:336`、`FactoryInvoiceAgent.cs:289`）；幣別是 `Ref_Currency`（`:205-208`）。匯入時略過 `DESCRIPTION = 'PDER'`、數量 ≤ 0、商品在 AP 找不到對應 Item 的列（`:273-276`）。
  - 〔推導〕E 的工廠貨款與大胖子表 Y 欄（取自 AP）會不同的情況：AP 略過了找不到 Item 的列；使用者在 AP 改過 Payable；Payable 過了 Reviewed 之後 PBSC 發票又異動（`:361` 只更新 Draft、Reviewed）。實際筆數沒有用資料比對過。
  - 含稅與否從程式看不出來；工作包 E 原本單筆推導（14,100.00 → 1,622.12 與申報表一致）因算法相同仍適用。
- 表改建在 CAPBARBELL（T10 移除後是 6 張）；BOL 直接讀 `PO_BOL`；`C_PM_TaxRefund_Payable` 改成發票快照；出口公司用 `PO_BOL.EXPORT_COMPANY`。
- AA「工厂到票日期」原設計是每張 Payable 填一個；改用發票後變成每張工廠發票（輸入方式本來就在 CheckList 第 11 項確認中）。
- Z 公式改用與 C 共用的那一份（現行工作包 E §2.4 是 B/L Date + AP 付款天數 + 3）。
- 月結凍結（T5）用自己的關帳表，不依賴 AP。分錄紀錄（T10）已移除（Steve 2026-11-17：E 只做退稅登錄與追蹤，不產生分錄）。
- 計算規則、狀態、申報表對回 BOL（§2.3～§2.9）可沿用；畫面（T1、T3、T4、T6）照 Shipment Mgmt 重寫。
- 〔定〕附件上傳由 Will 自行處理。參考〔代理〕：PBSC 有通用附件機制（`CAPAttachment` 以 ApplicationType + DataType + SourceID 指到所屬資料、`CAPFiles` 存實體檔，檔案在 PBSC 網站主機磁碟）；下載與作廢通用（`CAPAttachService.asmx` 的 `GetBuffer`／`GetFile`）；上傳每個功能各寫一支；掛在 BOL_NO 底下的先例是中國海關預錄單（`ChinaCustomController.cs:146-155`、`ChinaCustomService.cs:426-449`）。

## 3. 上線順序

- AP 線：A、D 各自可上，沒有先後。
- PBSC 線：會計月份表（B）隨時可建；AP API 端點（C）→ 大胖子表（C）；E 不依賴 AP API，但大胖子表的 R～X、AA 要等 E。
- AP API 回 D 的資料，與 D 的先後實作時再談。

## 4. 待確認

- CheckList 第 11 項：AA 工厂到票日期的輸入方式（Steve 正在跟使用者確認）。
- CheckList 第 12 項：已定（N 用參數、AD 這一期不取資料）。
- CheckList 第 13 項：I、K、L、P、Q 由誰、何時填；SGMV 以 RMB 付款時 P、Q 記什麼（Sarah）。~~決定 `C_PM_ExportInvoiceExt` 與 D 的 T5 留不留。~~〔2026-11-17〕`C_PM_ExportInvoiceExt` 已定取消，不再等這一項；I、K、L、P、Q 由誰填的問題本身不變。
- Date Field 選單裡 Payment Date 等 AP 日期的查詢條件：Steve 要跟 QA 了解（2026-11-12）。結果會決定 AP API 要不要支援「依日期找發票號」。
- Z 欄付款天數的來源。
- ~~Y 欄納入哪些狀態的 Payable（Phase 3 #4，Sarah）。~~ 2026-11-16 已定，見上。
- 手續費要不要產生分錄：付款不加手續費欄位，不用處理。
- E 的工廠貨款與 Y 欄的實際差異筆數（要查正式站，未做）。
- DEV 上 Will 的 E 程式不在 git；部署 A、D 到 DEV 前要跟他對，避免互相覆蓋〔推導〕。

## 5. 查證的事實（供改文件時引用）

- 匯入歷史〔查證，Steve 2026-11-12 在 CAP-DB 的 AEP 庫執行，腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\已完成\查證_匯入歷史表索引與完整度_正式站.sql`，結果在同資料夾 `查證_匯入歷史表索引與完整度_正式站_結果.txt`〕：
  - 索引 `IX_C_AP_Payable_Import_History_Import`（SourceFromID、ImportType、Status、CreatedOn），另有以 PayableUID 開頭的索引。
  - `Factory_ExportCompany` 有效 67,981 筆（2021-07-06 起），發票號沒有空值；每張發票只對到 1 張 Payable；指到的 Payable 全部存在。Status 0 另有 5,673 筆。
  - `Export` 類型 0 筆（D 還沒上線）。
  - 2023-12-30 起、同付款公司、沒有任何匯入歷史的 Payable 只有 12 張（來源沒有追）。
- 工廠 Payable 的 `InvoiceDate`＝工廠發票日，三種工廠匯入都一樣（`FactoryInvoiceAgent.cs:83`）；B/L Date 只在 ExportCompany 模式算到期日（:239、:250）；併入既有 Payable 時日期不更新。
- 順帶發現、未追：`D:\Source Code\AEP\InvoiceImporter\PBSC.C.AP.Synchronization.Lib\AEPContext.cs:79` 會產生把 DueDate 重算為 InvoiceDate + 付款天數的更新腳本；何時執行、範圍未查。AB 現在取 AP Due Date，若這支對 ExportCompany 模式的 Payable 執行會影響 AB。
- 出口發票工廠別 G、H 可在 PBSC 由 `CAP_GET_INVOICE_EXPORT_DETAIL` 算出，但 Steve 決定除 A～F 外從 AP 抓，不採用。
- git〔查證 2026-11-12；commit 編號已換成 2026-11-13 兩個 repo 上 GitHub 後的新編號，`PBSC.C.AP` 的分支另已改名，見分工總表抬頭〕：`D:\Source Code\AEP\InvoiceImporter` 在 `feature/PBSCB-XXXX`（8dd33e5，含 B）；worktree `D:\WT\PBSCB-XXXX\B\InvoiceImporter`（`PBSCB-XXXX-B`，a4a7249）、`D:\WT\PBSCB-XXXX\D\InvoiceImporter`（`PBSCB-XXXX-D`，4f326fd，已合進 feature）；main 在 636d576。

## 5.2 G、Y 欄資料查證（2026-11-12，正式站 CAP-DB）

- 樣本：2026 DJCP 大胖子表 MAY 分頁 5 個 CAP#（HCH38-142、IL38-133、IL38-141、IL38-144、IL38-145），34 列（33 列工廠直出 + HCH38-142 轉艙合併一列）。腳本與結果：`D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\已完成\查證_Y欄對PBSC工廠發票金額_正式站.sql`、`查證_G欄對PBSC出口發票金額_正式站.sql`（各有 `_結果.txt`）。
- Y〔查證〕：Excel Y 與 PBSC 工廠發票（TYPE = FACTORY，依 CAP# + VENDOR_NO 加總）33 列中 32 列相同、1 列差 0.01。~~Steve 定 Y 取 PBSC 工廠發票金額。~~〔2026-11-13 改〕Y 取 AP 的工廠 Payable 金額（`C_AP_Payable.Amount`，依 CAP# + 工廠加總），與 §2 C 欄位來源表一致。原則（Steve）：跟實際付款、做帳有關的以 AP 為準；有存好的資料直接抓，沒有的可新寫方法取即時資料，但要快，不沿用 Procurement Report、Cover Sheet 的取數方式。這裡的比對只說明 PBSC 工廠發票金額與 Excel 一致，AP 工廠 Payable 對 Excel Y 尚未比對。轉艙列不同（Excel 17,500 對 PBSC TJDC 發票 17,943.13）。
- PBSC EXPORT 發票（DJCP-E，RMB）依工廠拆出的金額〔查證〕：和工廠發票金額完全相同（例 HCH38-142 HBDB 都是 90,400.74），轉艙那張 TJDC 也是 17,943.13。
- G〔查證〕：Excel G = PBSC EXPORT 發票工廠別金額 ÷ 1.13 × 1.01，34 列中 32 列差 0.01 以內、最大差 0.02，比例全部是 0.893805～0.893806。也就是 Phase 4 文件 §2.7 的「算法乙」（`CAP_GET_INVOICE_EXPORT_TOTAL_TOOL` 的公式；R = 13% 時 (1 + VAT − R) = 1）。
- 影響〔推導〕：D 現行 `ExportInvoiceAgent_Asia.AccumulateContractAmount` 用算法甲（數量 × 單價加總），算出的 G 會等於工廠金額，比 Excel G 多約 11.9%；Payable.Amount（SGMV 要付的金額）也會跟著錯。工作包 D T4「要改的地方」第 9 步已寫好「結果支持算法乙時停下回報 Steve」與要先定的四件事。2024 年的大範圍比對（`docs\SQL\比對_G欄算法甲乙_2024.sql`，Phase 4 待決 #3）結果還沒回來，這次是 2026 年 5 個 CAP# 的樣本。〔2026-11-17〕G 的算法已定（見下方 2026-11-17 那一條），`比對_G欄算法甲乙_2024.sql` 已刪除，不再做 2024 年的大範圍比對。
- 〔定〕一般列的 G 從 AP 取：D 匯入出口發票時算好合同金額（含工廠別），報表經 AP API 讀；算法細節在實作階段再討論（Steve 2026-11-12）。CLAIM 列的 G 另外討論。D 現行算法甲會算成工廠金額，實作時要改。
- 〔定〕一般列 G 的匯入做法（Steve 2026-11-13 同意）：①匯入程式自己算，不呼叫 `CAP_GET_INVOICE_EXPORT_TOTAL_TOOL`；②逐明細列算、逐列進位，再依工廠加總；③參數從 PBSC 讀、不寫死；④Payable 表頭金額 = G，明細每列放換算後金額，尾差放最後一列；⑤工廠別 G 照樣存 `C_PM_ExportInvoiceFactory`。
- 〔定，2026-11-17 改〕明細單價與每列金額改照 PBSC 出口合同畫面（`ExpDoc4NBCP4RMB.aspx.vb`）的算法（Steve 2026-11-17：使用者兩邊對照才不會有疑慮）。單價是每單位的公式價（小數 8 位），每列金額 = 數量 × 單價（小數 2 位），表頭與工廠別用每列金額加總，不需要尾差調整。上一條的 ④「明細每列放換算後金額，尾差放最後一列」作廢；①②③⑤不變。免費樣品與品類 PDRF 的列沿用 AP 既有的 Free 機制（數量、單價照存，不計入表頭與工廠別金額），不照 SP 把 `UNIT_AMT` 算進 G；樣品單（`ORDER_TYPE = 'SMP'`）的出口發票照常建。依據〔查證〕：正式站 GA38-074 對合同畫面，18 列金額都相同，但上一條寫法的單價和合同不同。細節在工作包 D §2.2。
- 〔查證，2026-11-13 讀本機 `D:\Source Code\~SQL\Procedure\WenData\CAP_GET_INVOICE_EXPORT_TOTAL_TOOL.sql`，未對正式站現行版〕匯入程式要照的規則：利潤率取 `PO_VENDOR_RATES`（TYPE='Export Company Profit'，依出口公司與 B/L 日期，49–55 行；不是 SystemParameter）；NBCP-E 一律新公式，其他出口公司要 `SystemParameter` `InvoiceParameter4B`／`NewRMBCalculation4<出口公司>` 在 B/L 日期生效才用新公式，DJCP-E 否則走舊匯率算法（168–170、176–177、206 行）；基礎金額 = `PO_DETAIL.VENDOR_COST` × 數量，SHIP_TO_STATE 為 HK／TJ／SH／NB／TW 時改用 `TOTAL_AMT`（67、169 行）；免費樣品與品類 PDRF 的列直接取 `UNIT_AMT`（167 行）；退稅率先品項、再品類、最後預設值，依 B/L 日期（211 行）；VAT 依發票日取日期區間參數（39 行）。
- 未查：2024 NBCP 全年吻合度（`比對_G欄算法甲乙_2024.sql` 11/12 因缺 USE 失敗，11/13 已補 `USE CAPBARBELL`；〔2026-11-17〕算法已定，腳本已刪除、不重跑）；TJZYJ-E 有無 `NewRMBCalculation4TJZYJ-E`；DJCP-E 新算法生效起日。
- Procurement Report〔查證，腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\已完成\查證_G欄對ProcurementReport_正式站.sql`〕：會議紀錄說 A～G 從它取。它的來源表 `BQ_PROCUREMENT_LN` 依 BOL + 工廠 PO 一列：`EXPORT_NTDUSD`／`EXPORT_TTL` 是整張 BOL 的出口金額（USD，每列重複；HCH38-142 為 71,537.63，扣 `EXPORT_CLAIM` −19.87 後 71,517.76），`EXPORT_ER` 是匯率，`FAC_RMBNTD` 是工廠金額（= Y）。沒有任何一欄等於 G，所以系統沒有存 G，使用者是自己換算的〔推導〕。另 C 欄的 `MARKS` 也是從 `PO_FACT_PO_HEADER.MARKS` 取（Steve 已告知）。HCH38-142 的 `EXPORT_CLAIM` −19.87 USD × 7.66 ÷ 1.13 × 1.01 ≈ −136.04 RMB，和 CLAIM 列 −136.87 接近但不相等。
- CLAIM 列〔查證，腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\已完成\查證_CLAIM列對PBSC_CR_DR發票_正式站.sql`；2026 DJCP 大胖子表 JAN～OCT 共 50 列〕：
  - 工廠 claim（C 欄「CLAIM 工廠」，約 30 列）：Excel G = PBSC CR-EXPORT 發票金額（出口公司開，RMB）、Excel Y = CR-FACTORY 發票金額（工廠開），兩者逐列完全相同（例 CA38-163：98,318.58／110,000；CA38-124 為兩組發票合計 7,971.80／8,918.94）。
  - 出口公司 claim（C 欄「CLAIM DJCP」，D 欄 DJCP／TJDC）：Excel G = 只有 CR-EXPORT、沒有 CR-FACTORY 的發票（例 HCH38-142 −136.87 = 發票 1433869 的 136.872；IL38-265 −347.06 = 兩張合計），所以沒有 Y。
  - 歸屬：claim 列放在發票 `APPLY_TO`（被套用訂單的 MARKS）所屬的 CAP#，不是發票本身開在哪張 BOL（例：發票 1457395 開在 HCH38-126-1 的 BOL，Excel 放在 CA38-238）。
  - 正負對沖配對（「…船后调整」與「…船后调整船后」，以及 HCH38-218 ±9,081.60）：PBSC 找不到對應的 CR／DR 發票。這就是會議紀錄 29～31 行「報關金額跟船後金額都要顯示，因此會有兩行；匯出的 Cover Sheet 顯示船後金額」，不是可以省略的手動調整（2026-11-12 Steve 指正；我原本推成「使用者手動調整、可不呈現」是沒有對照會議紀錄）。報關金額與船後金額在系統的來源還沒查，併「一票兩列」一起談。
  - 船后列來源〔查證，2026-11-12 正式站，腳本 `D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\查證_船后列來源_正式站.sql`；2024 大胖子表 10 個 CAP#、13 組〕：PBSC 工廠發票（TYPE = FACTORY）依 CAP# + 工廠加總 = Excel 報關列 Y + 船后列 Y，12 組完全相同、1 組差 0.01（HCH36-082 JSBX）。也就是 PBSC 的工廠發票存的是船後金額。發票明細沒有任何 OVERAGE／SHORTAGE／EXTRA ITEM 列，這批也沒有對應的 CR／DR-FACTORY，兩個假設都不成立。報關金額（Excel 報關列）在 PBSC 哪裡還沒找到；工廠發票的 UPDATE_DATE 都在發票日後約 10 天，推測發票在船後被改成實際金額〔推導〕。報表是否需要顯示報關金額已加進 CheckList 第 19 項（QA），需要才去查來源（Steve 2026-11-12）。
  - 〔定〕工廠 claim 的 G：D 擴大範圍，把 CR-EXPORT 匯進 AP，G 從 AP 取；Y 讀 PBSC 的 CR-FACTORY（Steve 2026-11-12）。
  - 〔定〕claim 列放在發票 `APPLY_TO` 所屬的 CAP#（Steve 2026-11-12）。
  - 〔定〕CR／DR-EXPORT 匯入做法（Steve 2026-11-13 同意）：①G 直接存發票金額，CR 為負、DR 為正，不換算；②新寫一支匯入，付款公司 SGMV、對象出口公司，參照 `DebitMemoInvoiceAgent_Asia`（第 86 行已有依 `APPLY_TO`＋`APPLY_FACTORY_NO` 找所屬 CAP# 的邏輯）；③工廠別寫一列到 `C_PM_ExportInvoiceFactory`，工廠取 `APPLY_FACTORY_NO`，沒有記 `'N/A'`；④匯入歷史用新類別，不用 `DebitMemo`；⑤狀態 Closed、出口公司 NBCP-E／DJCP-E／TJZYJ-E 全部匯入，不在匯入端過濾。CheckList #16、#17、#18、#20 都不擋 D。
  - 〔查證 2026-11-13〕`DebitMemoInvoiceAgent5566`（PBSCC-5097，2021）曾用同一批 CR／DR-EXPORT 發票（`PBSCContext.GetCRDRExportInvoice`，第 919 行）建「出口公司付工廠」的 Payable，匯入歷史類別 `DebitMemo`；PBSCC-5338（2022-03）後改用 CR／DR-FACTORY。所以 2021–2022 有一批 CR／DR-EXPORT 發票號已在匯入歷史，新匯入要用新類別避開。這支現在是否還在排程執行未查。
  - 未查：CR／DR-EXPORT 匯進 AP 用哪個會計科目（是否與一般出口發票的 T7 共用）；NBCP、TJZYJ 的 CLAIM G 是否也等於發票金額（樣本只有 DJCP）。
  - 待使用者確認（CheckList 第 16～18 項）：工廠 claim 的退稅怎麼算（Ellyn）、出口公司 claim 的工廠欄顯示什麼、PBSC 有但 Excel 沒有的 claim 發票（HCH38-290 FJZD）。
  - 另有 CR-SGMV／DR-SGMV 發票（SGMV 開，USD，金額小），和大胖子表 CLAIM 列對不上。HCH38-290 有一組 DR-EXPORT 536.28／DR-FACTORY 600（FJZD），Excel 沒有對應的 CLAIM 列，原因未查。
- SGMV 類型發票（MAVIET SUPPLIES，USD）明細幾乎都被 `CAP_GET_INVOICE_EXPORT_DETAIL` 的規則排除、工廠記 N/A，不是 G 的來源。
- CR／DR〔查證〕：HCH38-142 有 DR-SGMV 484.63（OVERAGE: DR1 SA）、IL38-145 有 CR-SGMV 0.01（SHORTAGE: DR1 SA）；和 HCH38-142 的 CLAIM DJCP（G = −136.87）金額對不上，CLAIM 列的來源未明。

## 6. 動手時要做的事（Steve 說動手後才做）

- 分工總表：§2.3、§2.4（BOL 表與寫入函式）刪除，改寫成「用匯入歷史」；§2.5 週次改指 PBSC 函式；§2.6、§2.7 只剩 A、D；§2.8 欄位來源；§2.10 會計月份表改 CAPBARBELL；§3 分工、§4 上線順序、§5 共用檔案。
- 工作包 B：只留會計月份表。
- 工作包 D：照第 2 節。
- 工作包 C、E（Will 的包）：先列改法給 Steve 同意，並提醒 Steve 通知 Will。
- 待確認 CheckList：共用 Payable 分攤等已消失的題目要更新。
- 交接摘要、專案 memory `reference_bql_payment_mgmt_handover.md`、`C:\Users\user\.claude\memory\open_issues.md`。
- 程式與資料：退掉 B 的 commit 與 DEV 兩張表；D 的上線分支從 main 重建。

---
<!-- 以下為附錄:修訂紀錄。 -->
## 附錄. 討論過程與我的誤判（2026-11-12）

- AB、AA 用了舊定義，Steve 指正：AB＝AP Due Date，AA 還在跟使用者確認。
- Z 與 AB 都對到 Due Date，Steve 指正：Z 是大胖子表特有欄位，照 Excel 邏輯。
- 我先提把收匯搬到 PBSC；Steve 的理解是收匯＝SGMV 的付款資料，採用。
- 我說「兩張延伸表都保留」沒有逐欄查，Steve 追問後更正為：工廠表保留、延伸表看第 13 項。
- 會計月份表我一度寫成「移到 PBSC、改由 C 處理」，Steve 指出沒定過、也不是 C 的範疇；之後 Steve 定案建在 CAPBARBELL（負責包仍是 B）。
- B 先定「選項二」（拿掉 `C_PM_BOL`、對照表記 BOL_NO），第二次覆盤發現匯入歷史就能取代，Steve 定案整張拿掉。
- A 的沖銷單我寫成「排除規則改由 AP API 負責」，Steve 指正：AP 報表排除是 A 包 T8 改原程式邏輯。
- E 我寫「工廠 Payable 經 API 取」是把舊設計照搬；Steve 指出 PBSC 就有發票資料。這是要求完整覆盤的起因。
- 第一次覆盤只重列結論，沒有逐項問「新架構下還需不需要」；列的缺口裡，憑證（Steve 早說過與 PBSC 相同）、對帳 SQL（只是工作包細節）、週次（分工總表 §2.5 已有答案）都不該列。
- 我寫「AP 沒有任何畫面讀 D 的表」講得不清楚，Steve 指正 D 的目的；我指的只是兩張延伸表。
- AP API 我原本以為要新建專案（照舊工作包 C 的 T1），Steve 給網址後才查到已經存在。
- 查證腳本的中文 PRINT 沒加 N 前綴，輸出變問號；全域記憶有這條規則但專案索引沒有指標，已補。

## 大胖子表欄位 10 點討論結論（2026-11-13）

細節、統計與依據見 `D:\Claude Cowork\BQL\Payment Mgmt\docs\欄位盤點-大胖子表_20261112.md` §1 與 §5.5；試算表「欄位對照」頁已同步。

- 選來源的原則（Steve）：使用者的數字全部出自 PBSC，「它來自 PBSC」不是選來源的理由。跟實際付款、做帳有關的以 AP 為準；有存好的資料直接抓，沒有的可新寫方法取即時資料，但要快，不沿用 Procurement Report、Cover Sheet 與轉艙 SP 那套取數方式。
- 使用者的資料流向〔查證〕：A～F、J、Y 來自 Procurement Report（2026 年 117 組：Y ＝ Factory TTL 116 組、J ＝ ER 117 組）；G 抄 Cover Sheet RMB 頁籤的工廠欄（55 組中 53 組相同，另 2 組是船後 CLAIM、淨額相同）。

| 點 | 結論 |
|---|---|
| 1 Y | 取 AP 工廠 Payable 金額（`C_AP_Payable.Amount`，依 CAP# + 工廠加總）。算所有有效狀態（`Status > 0`，CheckList #21）；AP 金額對 Excel Y 已比對，1,878 組中 1,840 組相同、其餘是工廠 CLAIM 列與尾差（#24） |
| 2 Comment | 不實作 |
| 3 H、I、L、P、Q | 統一：預設隱藏，這一期不取資料、不做輸入，顯示空白 |
| 4 K | 待 Sarah 確認三題（CheckList #13），答覆前這一期不取資料 |
| 5 N | 以 Fizz 會議紀錄第 97 行為定版：用參數（目前 20），每筆匯款記一次、記在該筆匯款第一列（用 M 分）。5 筆是 10 的原因待 Sarah（CheckList #22） |
| 6 E | 要做，只在轉艙列顯示原進倉 PO，網頁名稱 `Origin CAP PO#`。取法待定（CheckList #25） |
| 7 C | 照 Excel 格式：第一張寫全名、後面只寫最後一段、`/` 分隔；前段不同寫全名；依 Marks 排序 |
| 8 R | 表名更正為 `TaxRate` |
| 9 X | 留到退稅功能討論 |
| 10 隱藏欄 | 保留、繼續隱藏，已更新 |

待確認事項一律記在「待確認 CheckList (Payment Mgmt)」試算表（https://docs.google.com/spreadsheets/d/1Sb3VPv2BGXz5Cd-K99aeeQzYEuuP8Ht7I16UioyPKvs/edit），本節不另列清單。2026-11-13 新增第 21～28 項，更新第 11、12、13、14、15 項（第 13 項改名為只問 K 自營匯率）。
