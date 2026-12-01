# 交接摘要:Payment Mgmt（大胖子表系統化）

> 最後修訂:2026-11-18 10:10

- 用途：新開 Claude 對話時先讀本檔，接續先前的討論。內容細節以下方列出的檔案為準，本檔只做索引與現況整理。
- 來源：claude.ai/code 雲端對話（2026-08-12 ～ 2026-11-06）。
- 標示：〔查證〕＝直接讀檔或實際執行確認；〔推導〕＝由查證事實推出、未直接驗證。
- 票號（2026-11-11 Steve 告知）：主票 PBSCC-6709「Issue of Payment Mgmt」；子票 PBSCC-6710 Phase 1 預付／借款（A，Steve）、PBSCC-6711 Phase 2 BOL 導入（B，Steve）、PBSCC-6712 Phase 3 大胖子報表（C，Will）、PBSCC-6713 Phase 4 SGMV 作為 PayBy（D，Steve）、PBSCC-6714 Phase 5 退稅（E，Will）、PBSCC-6715 會計清單與協調事項（Steve）。JIRA 資料夾 `D:\JIRA\【PBSCC-6709】Issue of Payment Mgmt`（範本腳本建）。2026-11-13 `PBSC.C.AP`、`InvoiceImporter` 推上 GitHub（組織 `bltwcp-cap`，private），commit 編號全部換新，本檔的編號已換成新的；`PBSC.C.AP` 的分支改成正式票號，`InvoiceImporter` 的分支名與 worktree 路徑 `D:\WT\PBSCB-XXXX\` 仍是暫用票號。`PBSC.C.AP` 的交接說明在 `D:\Source Code\AEP\PBSC.C.AP\docs\交接-PBSC.C.AP上GitHub.md`，新舊對照在 `D:\Backup\PBSC.C.AP_GitHub前_20261113\commit_map.tsv`；`InvoiceImporter` 的舊 commit 用本機 tag `backup/pre-github-20261113/<分支名>` 找。本檔較早日期的敘述裡，分支名保留當時的寫法。

---

## 1. 專案概要

- 大胖子表：Export 公司（NBCP-E 等）以 Excel 管理的付工廠貨款、收匯、退稅總表，目標是系統化。
- 架構定案為方案C（主管裁示）：以既有 AP 系統為主體擴充，不另建彙整資料庫，不牽涉 BA 系統。
- 大胖子表報表：新架構 React＋API（唯讀），以 token 識別檢視權限。
- 退稅：做在 PBSC，表建在 CAPBARBELL，不取 AP 的資料（架構調整結論 §2 的 E）。
- BOL：不另建主檔與對照表；PBSC 直接讀 `PO_BOL`，AP 這邊從 BOL 找 Payable 用既有的匯入歷史（分工總表 §2.3）。

## 2. 檔案位置

**本機 md（未定稿期間的工作主版，有出入時以這些為準）**

- `Payment Mgmt\docs\PBSCC-6709\`（2026-11-09）：五包並行派工的分工總表與工作包 A～E（A＝Phase 1 … E＝Phase 5）。跨包共用的表結構、寫入函式、週次、頁面插入位置、合併順序都只寫在分工總表 §2、§4；各包施工步驟在工作包。PBSCB-XXXX 是暫用票號。
- `D:\WT\PBSCB-XXXX\<包>\`（2026-11-09）：各包的 git worktree。可改的 repo 各有一條分支，從該 repo 的整合分支開出（`PBSC.C.AP`：整合分支 `feature/PBSCC-6709`，各包 `PBSCC-6710`、`PBSCC-6713`；C、E 改做在 `PBSC.CAP.WebApi` 的 `feature/PBSCC-6712`、`feature/PBSCC-6714`；`InvoiceImporter`：整合分支 `feature/PBSCB-XXXX`，各包 `PBSCB-XXXX-B`、`PBSCB-XXXX-D`）；沒有 git 的相依資料夾是指回 `D:\Source Code\AEP\` 的目錄連結。規則在分工總表 §2.1。
- `Payment Mgmt\docs\Phase2_BOL資訊導入_實作細節.md`：Phase 2 原本的資料模型與 Importer 改動設計，已被架構調整取代，只剩會計月份的需求出處（檔頭有註記）。
- `Payment Mgmt\docs\Phase3_大胖子報表功能_實作細節.md`：Phase 3 WebAPI、token 發放、入口 Button、React 站、報表查詢（2026-11-06 初版，負責人 Will）。§11.2 有 17 條實地查證與方案C 的出入，待回寫方案C。
- `Payment Mgmt\docs\Phase4_SGMV作為PayBy就位_實作細節.md`：Phase 4 出口發票匯入修復（兩道關卡、新 agent 做法 B）、SGMV 基礎資料與 GroupMapping、收匯兩張新表與輸入畫面、G–Q 欄來源、SOP 範圍（2026-11-06 初版，負責人 Steve）。14 項待決；§二 有多條與方案C／交接摘要 §6 的出入，已回寫到下方 §6。〔2026-11-17〕文中的合同延伸表、收匯兩張新表與輸入畫面、BOL 對照的寫入、G 欄算法甲乙都已被後來的決定取代，檔頭有註記；實作以工作包 D 與分工總表為準。
- `Payment Mgmt\docs\Phase5_退稅功能_實作細節.md`：Phase 5 資料模型（退稅單／對照／申報批次／分錄紀錄）、會計三題三選項對照、狀態流、備查文件、月結凍結、R–X 欄來源（2026-11-06 初版，負責人 Will）。18 項待決；§二-4 與 §三-2 有與方案C 的出入（BelongToTypes 在 Compulsion repo、整包下載要另做、付款日兩套公式、ChartOfAccountMgmt 用的是 CompanyObjectFactory）。
- `Payment Mgmt\docs\雛型-退稅入帳登錄.html`：退稅頁籤的互動雛型（2026-11-06，Steve 指定需求）。仿 AP 系統 Ext.NET 外觀，其他頁籤只是示意；Tax Refund 頁籤 Company 必選（選項同 AP Company 清單的 NBZH、TJZHJ，Steve 2026-11-06：退稅由每間出口公司各自處理，是查詢必填條件）、可多選上傳 Ellyn 的申報表原檔（.xls／.xlsx，SheetJS 解析，同批次兩張表合併成一列，關連號＝申報年月＋批次，明細筆數可展開）（UTF-8 逗號分隔或 JSON：關連號、明細列、總金額），跳出視窗列出每個檔案的檔案名稱、關連號、可退稅金額（取總金額）、使用者填實際退稅金額（依銀行入帳），自動算差異與合計，確認後進主清單。有「載入 3 個範例檔」與「查看範例檔格式」按鈕。純前端，不寫資料庫。同檔已發布為 Artifact 供 demo：https://claude.ai/artifact/89zTXp2BQLMN5nGWq4rKqh（私人，要從頁面 Share 分享給看的人；之後改本機檔再重新發布同一路徑即可更新同一網址）。 11/09 第 6 版改成三層呈現（出口月份→申報次→BOL，仿大胖子表 2015-2024 頁籤），同一個 Artifact 網址。
- `Payment Mgmt\docs\技術筆記-PaymentMgmt開發環境.md`：給新接手工程師的建置說明（repo 相對路徑、工具鏈、AP 與 Importer 怎麼建怎麼跑、設定檔鍵名、Phase 3／5 特有事項）；§八列了 5 項要 Steve 補的（SVN 位置、DEV 資料庫帳號、建表流程、Node 版本與部署主機、Will 的權限）。
- `Payment Mgmt\docs\交接摘要-PaymentMgmt.md`：本檔。
- `Payment Mgmt\docs\預付款與沖銷單流程圖.svg`／`.png`：新架構（模型甲）下預付款→付款→自動沖銷單→真發票淨額付款的七步流程與分錄，給會計看的版本（2026-11-06）。
- `Payment Mgmt\docs\退稅認列時點三選項.svg`／`.png`：退稅四個時點（出貨、付工廠貨款、申報、入帳）與 Q1 三個認列選項的時序圖，給會計看的版本（2026-11-06）。
- `BQL\CLAUDE.md`：BQL 流程梳理，以及「相關系統與原始碼位置」一節。

**本機原始資料**

- `Payment Mgmt\From Sarah\`：大胖子表 Excel（2024 年 1～7 月）、大胖子表邏輯.xlsx、ProcurementReport。
- `D:\Claude Cowork\BQL\Payment Mgmt\2026_DJCP EXPOR_NEW 20261104 1.xlsx`（2026-11-10 Steve 放入）：2026 年 DJCP 的大胖子表，JAN～OCT 分頁，Trading Co. 全是 SGMV。33 欄的欄名與 2024 版相同，GP（AE = G − N + S − Y）、GP%（AF，只算 SGMV 的列）公式沒變〔查證〕。和 2024 版的差別：AG 出口發票開具時間整年沒填（2024 版九成有填）；沒有借款列，預付列 33 列的 C 欄都是 PO#（2024 版有 19 列借款，預付列 71 列裡 40 列寫的是模具費之類的說明）；AB 貨款預計支付日期 1,830 列有 1,764 列等於 Z 出口起算付款日，其餘是 Z 往後延整週〔查證〕。F 欄 B/L Date 在 2024、2026 兩份表的月分頁全部是星期六；Z 用的天數取自表內「工廠付款條件」頁，「B/L 60」記成 56 天；所以 2026 年的 Z 全部落在星期二，AB 也有 1,828 列是星期二〔查證〕。系統的 `C_AP_Payable.DueDate`（出口公司模式）= 提單日當天或之後最近的星期五 + AP 付款條件天數（`FactoryInvoiceAgent.cs:235-250`）。2026-11-10 正式站查證（Steve 用 SSMS 跑 `docs\SQL\已完成\查證_到期日_AP與大胖子表Z_2026_正式站.sql`、`docs\SQL\已完成\查證_BL日_PBSC與大胖子表_正式站.sql`，結果在同資料夾的 `_結果.txt`）〔查證〕：F 欄 = PBSC 提單日所在 CAP 週（週六～週五）的週六——兩份表 874 個 CAP# 全部對到 PBSC，880 組提單日有 875 組落在那一週，例外 5 組（HCH36-035、NJ36-015、ON36-032-2、IL38-121-1、IL38-121-2）表上記到較晚的週；AP 到期日減 Z（2026 表 2,023 列有 1,018 列對到 AP，其餘沒對到的原因沒追）：B/L + 60 的 905 列全部晚 7 天（AP 算 60 天、表上算 56 天，到期日落在星期二）；B/L + 28、B/L + 21 的 84 列全部晚 3 天（落在星期五）；PBSC 付款條件寫 B/L + 35 的 9 列早 32 天（到期日 = 提單週的星期五）；PBSC 寫 B/L + 0、表上 28 天的 2 列早 25 天；表上 Z 空白 18 列。換算式：AP 到期日 − Z = AP 天數 − 表上天數 + 3。B/L + 35 那 9 列推測是 AP 沒有「B/L + 35」付款條件、對不到時天數存 0（`FactoryInvoiceAgent.cs:224-229`），正式站 `C_PaymentTerm` 沒查〔推導〕；表上註記 FJZD 2025/11/15、GDDL 2025/11/22 起改 B/L + 35。Steve 2026-11-10 決定先不處理（既有那幾票大多已過付款日；之後若導入大胖子表規則，AP 仍要有 B/L + 35 付款條件）。JAN～APR 分頁與 Wendy 給的會計月份一致（分工總表 §2.10）。
- `Payment Mgmt\Accouting_Payment_Sheet_week_date_toggle_fixed 1.html`：早期網頁雛型。
- `Payment Mgmt\From Ellyn\退稅\`（2026-11-06）：出口退稅申報系統下載的「进货明细申报表」「出口明细申报表」（202609-001 批次，.xls）與 `2026年出口退税明细20260901.xlsx`（每月批次的出口額、退稅額、申報日期、退稅時間）；`Payment Mgmt\Recap.docx`（11/09 Steve 自 From Ellyn 移出並改名）是 11/06 會議紀錄，**整理老闆指定原則、須遵守**：Cover Sheet 0.01～1 元誤差直接用報關數據（Phase 3）、退稅資料來源上傳申報表、容許 1 美元誤差、延遲與差異加底色、Cover Sheet II 欄位依權限區分。逐條對照在 Phase 5 文件 §2.7；R3 底色、R4 權限、R5 誤差落在 Phase 3。
- `Payment Mgmt\文中使用的會計科目 1 1.xlsx`（8/25）與 `From Sarah\文中使用的會計科目.xlsx`（8/21）內容不同：8/25 版多 4 個科目（213009 MYLD、213010 PKAM、214506 TJZYJ、214507 IDBR），ZYL 立帳否 N→Y。兩份都是 Wendy 建的科目表（檔案屬性建立者 Wendy），8/25 版為較新版。Steve 2026-11-08 裁定兩份先都保留。本機 `Payment Mgmt — 階段規劃 CheckList.xlsx` 已於 2026-11-06 刪除，Google 試算表是唯一版本。

**原始碼**

- `D:\Source Code\AEP\PBSC.C.AP`：AP 系統（五層架構＋APWebSite）。Prepayment／Debit Memo 案的 `DISCUSSION_Prepayment_DebitMemo.md`、`會計確認清單_Prepayment_DebitMemo.md` 在其 `docs\` 下。
- `D:\Source Code\AEP\InvoiceImporter`：發票匯入批次。

**雲端硬碟（Work > Project > BQL > Payment Mgmt）**

- [Payment Mgmt — 階段規劃 CheckList](https://docs.google.com/spreadsheets/d/11lri3CMnOj_mJfpztHArsGuTzMq7D9UyBGRBBnMgjD8/edit)：進度追蹤主版，四個頁籤：總覽、CheckList、已定調備忘、工作量估算。2026-11-06 總覽加了「負責人」欄（E 欄，狀態之後，與 CheckList 頁籤同序），並依主管預計安排填入兩個頁籤：Phase 1、2、4＝Steve，Phase 3、5＝Will；跨期列未填。同日下午把三個頁籤統一成一套資料：總覽是儀表板，項目數、完成數、估時低／高、條件項最多（h）全部是公式，分別從 CheckList（COUNTIF／COUNTIFS）與工作量估算（SUMIFS，類型＝基本或條件）帶出，第 8 列為合計；工作量估算第 42～50 列彙總區的類型欄已改為「小計」，否則會被 SUMIFS 重複加總；CheckList 的項目名稱與工作量估算逐項對齊（補了自動補成本科目改掛 Prepaid、Schema 與唯一索引拆成兩列、報表查詢、Phase 4／5 的驗收列，共 36 項），並加估時低／高兩欄（以 Phase＋項目名稱對工作量估算做 SUMIFS）；工作量估算加負責人欄（VLOOKUP 總覽）。所以項目名稱只能在兩個頁籤同步改，否則 CheckList 估時會變空白。工作量估算第 42～50 列的彙總區是公式（SUMIFS 以 A 欄 Phase 與類型篩選），2026-11-06 類型欄改「小計」後曾全部變 0，2026-11-08 已把篩選條件改為字面值「基本」／「條件」修復，數字與總覽一致。總覽 Phase 4 的前置／卡點補為「會計定 SGMV 付 Export 的做帳方式；Phase 2 的 BOL 對照共用函式」。
- [方案C 設計基礎與 AP 現況盤點（Google 文件）](https://docs.google.com/document/d/1hXx-972Kvm21iupjQsZlR2alAhfYXTx48d5XwyJdRpU/edit)：**2026-11-06 起為唯一版本**（Steve 裁定「只留 Google 版」，本機 md 已刪）。同日已同步三處差異（退稅日公式、出口公司會計系統、§七估時數字移除），修正 Phase 3～5 查證推翻的句子（Trading.InvoiceType 無作用、grep EXPORT 說法、BelongToTypes 在 Compulsion、整包下載要另做、SSO 不走 REST、WebAPI 路由與位置、token 存放），§九補 CheckList 與本機文件清單，新增 §十「2026-11-06 實地查證補充」17 條。之後改這份走 Docs API。
- [會計確認清單 — Prepayment／Debit Memo](https://docs.google.com/document/d/1ssYzNU7Vid78Yj0lbHsmIOLIB0ym-ukNL5tAD64hA5Q/edit)：六題。2026-11-06 共用背景的分錄表格已換成上述流程圖。
- [會計確認清單 — Payment Mgmt 退稅功能](https://docs.google.com/document/d/1YaGJnUt-PIweDUr_ZSU5A6TyS752ilku_LkqCdty7EM/edit)：三題。2026-11-06 Q1 的三選項表格已換成上述時序圖。
- [使用者確認清單 — 工廠貨款到期日（Payment Mgmt）](https://docs.google.com/document/d/1tAULNfMFrILIeasYCQ6wX3w05jYfWVcDu9Q7B13Wfj0/edit)：四題（2026-11-10 建，與兩份會計確認清單同資料夾）。大胖子表出口起算付款日與 AP Due Date 要不要統一；使用者直接在各題「回覆」填寫。
- [大胖子表 × 網頁 欄位對照表](https://docs.google.com/spreadsheets/d/1UxomX7w3BY3JkVC5Fa3TManwW62FbMxCYc3oGj9TEns/edit)：含 Steve 標記的 BA 欄位／AP 欄位。2026-11-08 依 Phase 3 查證把 I–Q、AA、AB、AD 的 AP 標記改為否，並加 M 欄「AP 標記說明」寫原因與落點。
- [落差說明與補充](https://docs.google.com/document/d/1MknPFAlgnPI2EWp0f09QDZIk8bkbfykApCj4DCn-YvE/edit)、[資料架構三方案評估](https://docs.google.com/document/d/1AwARIBye94PLJeHb55Rj0_Oiu0Hez22bCG2AK5pMx7w/edit)。

**放哪裡的分工（已定）**

- 自己頻繁修改的文件：本機 md，要交付時再轉 Google 文件。
- 兩份會計確認清單：留在 Google 文件，會計直接在上面填回覆，不可整份重新上傳覆蓋。
- 雲端資料夾分「待確認」「已確認」兩個子資料夾：2026-11-11 三份確認清單（Prepayment／Debit Memo、退稅功能、工廠貨款到期日）已移到「待確認」，連結不變；回覆確認完再移到「已確認」。
- CheckList：留在 Google 試算表，多人更新進度。

## 3. 階段規劃

負責人（2026-11-06 主管預計安排，已填入 CheckList 試算表；Steve 2026-11-09 確認照此分工）：Phase 1、2、4＝Steve；Phase 3、5＝Will；跨期三項未指派。先前提的三項調整（Steve 先做 Phase 2、Phase 4 報表 G–Q 接線與驗收移給 Will、新模組骨架由 Phase 2 先建）不採納，Phase 4 的 G–Q 接線由 Steve 自己做（2026-11-10 改為由 C 接，見本節末）。相依（2026-11-12 架構調整後）：各包的相依見分工總表 §4。

- Phase 1：預付／借款完善
- Phase 2：BOL 資訊導入
- Phase 3：大胖子報表功能
- Phase 4：SGMV 作為 PayBy 就位（注意是 Phase 4，不是 Phase 3）
- Phase 5：退稅功能
- 跨期：會計清單、Importer 改動時序協調、過渡期每週 Payment Report 人工比對

2026-11-09 已拆成五包並行實作（分工總表 `PBSCC-6709\PBSCC-6709_分工總表.md`）。合併順序 B → E → C → D，A 隨時可合併；報表 G～Q、AB、AD、AG、GP 由 D（Steve）接線，AA、R～X 由 C 接線（2026-11-10 改為全部由 C 接，見本節末）。Phase 1 沖銷做法 (c) 已於 2026-11-09 定案，傳票與三張報表併入 A 包。 2026-11-09 Steve 同意後，A、B 已合進 `feature/PBSCB-XXXX`（快轉合併、未 push）：PBSC.C.AP 的 feature 到 A 包最後一個 commit，InvoiceImporter 的 feature 到 B 包最後一個 commit。InvoiceImporter 主目錄本來就在 feature 分支上，所以 SVN 工作目錄會看到 B 的改動；SVN 照例上線後才 commit。D 包合 feature 後做 T8。 同日 Steve 裁定「新增資料表必備五欄，對照表也不例外」:`C_PM_BOL_Payable` 改主鍵 `UID`、`(BOLUID, PayableUID)` 唯一索引(B 包修正已合進 feature,DEV 已改結構),分工總表 §2.2 原本的「純對照表例外」已刪。 同日 Steve 裁定 `C_GroupMapping.MappingID` 照空字串定案（該欄 NOT NULL，與 NULL 行為相同），不改欄位定義；工作包 D、Phase 4 待決 #9 已改。 同日 A 包追加的 T14～T16（預付款取號與保留前綴 `PRE-`、With PO 預付款解鎖、送審自動補明細改掛 Prepaid）經兩輪獨立審查後，Steve 同意合進 `feature/PBSCB-XXXX`（快轉、未 push）；試合 D 包分支無衝突。A 包審查的 M5 裁定「找不到預設科目改報錯」只做預付款，記在 `D:\Source Code\AEP\PBSC.C.AP\docs\DISCUSSION_Prepayment_DebitMemo.md` B-4。 同日週次規則定為集團 CAP 週次（每年 2/1 所在週為第 1 週，週六到週五，同 PBSC `dbo.fn_getYearWeekNo`），回補範圍改從 B/L Date 2023-12-30 起（待 Sarah 確認）；B 包的修改經 Steve 同意快轉合進 InvoiceImporter 的 `feature/PBSCB-XXXX`，DEV 的 `C_PM_BOL` 週次已重算。A 包實測修正 Add 視窗打不開後也併進 feature；已通知 D 包把兩個 repo 的 feature 合進來重編重測。 同日 Steve 決定把會計月份（Sarah 需求：財務按月結帳，一週跨月或跨年時由 Wendy 設定截止日）納入本期：B 建 `C_PM_AccountingPeriod` 與資料腳本，C 的報表加會計月份選單（分工總表 §2.10、工作包 B T7、C T10）；D 包已合最新 feature 並重測通過。 2026-11-10 進度（只列 Steve 的 A、B、D；C、E 是 Will 的，開發階段不追）：A 包追加 T17 付款淨額防呆、T18 部分抵用，並新建 MSTest 測試專案 `AEP.PBSC.C.AP.Tests`（Unit 27、DevIntegration 9 全過），畫面在本機站台驗過；尚未合進 feature（下午狀態見本段末）。B 包 T1～T5、T7 完成，併入路徑也在 DEV 驗過；會計月份表 DEV 有 16 個月（2024-01～06 由大胖子表推得，2025-07～2026-04 由 Wendy 提供），2024-07～2025-06 與 2026-05 起待補；T6 對帳要等正式站回補。D 包 T3～T6、T8 完成，DEV 用假科目 `TMP-1001` 跑通審核→付款→收匯→補 I～L 全流程（腳本 `docs\SQL\已完成\建立_SGMV假科目_DEV.sql`，會計確認後換正式科目）；T7 的科目來源 Steve 11/10 確認就是會計給的 `文中使用的會計科目 1 1.xlsx`（SGMV 科目表：8 個銀行帳戶 111001～111008、各出口公司應付 213001～213010、5100 進貨等），不用再等會計；DEV 的假科目已換成這份的科目（見本段末）。T10 等 C 合併。三包改用 Opus 5.5 high；各包共用測試資源規則在 `D:\WT\PBSCB-XXXX\_共用資源規則.md`（固定埠號、DEV 測試鎖）。 2026-11-10 下午：A 包 T17、T18 與測試專案經兩輪審查判定可合併（審查報告 `C:\Users\user\AppData\Local\Claude-Data\claude_pzs8sxrjxfjjc\side-session-notes\local_dc088dc0-29a1-4b59-9d1b-65ce5cbf0d42\A包_審查報告_T17-T18-測試專案.md`），分支比 feature 多 4 個 commit（ddfb901、bf0cbc0、e32f0a5、6ebe917），等 Steve 決定 H1、M2、M3（§4）後合進 feature，D 包再合一次。D 包用會計科目表的正式科目在畫面跑完審核（213001 貸 131,672.62）→ 付款（銀行下拉 111001～111008、不預選）→ 收匯 → 補 I～L 與 AB／AD，沒有問題；測試鎖已放、AB／AD 測試列已刪，SGMV 的 230 預付科目沒設（§4）。B 包與 feature 一致，沒有新進度。Steve 放入 2026 大胖子表，分析與正式站到期日查證見 §2；Steve 提議考慮把大胖子表的到期日規則導入 AP，要問使用者的題目在 §5，AB 預設等這題結論。 同日 Steve 決定報表 G～Q、AB、AD、AG 與 GP 改由 C 接：C 是下游，直接讀 D 的四張表，不建 view；D 的 T10 刪除、內容搬到 C 新增的 T11，D 不再等 C；合併順序改 B → E，之後 C、D 沒有先後。分工總表 §2.8、§3、§4、§5 與工作包 C、D、E 已改（2026-11-10 18:36～18:37），要通知 Will（C、E 的負責人）。 2026-11-11 進度：開票，主票 PBSCC-6709，子票 A=6710、B=6711、C=6712、D=6713、E=6714、協調=6715；JIRA 資料夾 `D:\JIRA\【PBSCC-6709】Issue of Payment Mgmt`。程式註解改成子票號：A 3f7f153（33 檔 107 處）、B 8dd33e5（含三支建表腳本）、D 0471569／dae6146（只改 D 自己的 45 處）；A 的 C_AP_Payable 建表腳本、D 的四支建表腳本、BelongToTypes.cs（主票）由主 session 補改。Steve 同意後 feature 快轉：InvoiceImporter → 8dd33e5、PBSC.C.AP → 3f7f153（含 A 的 T17、T18、測試專案；H1、M2、M3 仍待 Steve 決定，H1 上線前要處理）；D 已合最新 feature（04c1b61、4f326fd）重編 0 錯誤，重跑付款→收匯等 Steve 在 D 的窗格登入。文件資料夾改成 `docs\PBSCC-6709\`、檔名前綴 PBSCC-6709_，分工總表 §2.1 新規則：新 commit、註解、SQL `Refernce` 用子票號；worktree 路徑、分支名、開票前的 commit 不改。雲端：三份確認清單移到「待確認」資料夾，另建「待確認 CheckList (Payment Mgmt)」試算表記錄對外確認大項（8 項）。D 查 DEV：其他公司的 230 預付預設科目多設 `2120-00 Prepaid-Others`，CAP-NB 是 `1151 预付账款`；SGMV 沒設時預付款功能會直接擋下。同日 Steve 決定 SGMV 暫不設 230（目前沒有預付款業務，日後要用時再請會計指定科目，D 包已記下要做的三件事）；D 合最新 feature 後畫面實測付款→收匯正常。

Phase 1 算在大胖子表完整功能的前置內：2024 年 1～7 月大胖子表的「预付／借款」共 90 列，Y 欄合計 77,011,063，一般列合計 199,014,552，約佔付廠總額 28%。〔查證〕讀 Excel JAN～JUL 工作表計算。

## 4. 待 Steve 裁定（只剩只有 Steve 能給的）

2026-11-08 盤點：四份 Phase 文件待決表共 51 條（去重 46），已在每份文件的待決表加「預設／處理方式」欄。技術慣例、文件既有結論、查證後只剩一個合理答案的，都填了預設值並標「可推翻」，不需 Steve 逐條裁定；Steve 寫 Phase 4 程式時才會碰到的做法選擇（關卡一做法、新 agent 新開或改寫、更新分支、Payable 欄位值、MappingID）標「實作時定」；要問別人的列在 §5。這裡只留下列幾項：

- 環境事實 5 項（技術筆記 §八）：SVN 位置、DEV 資料庫帳號取得方式、建表流程、Node 版本與部署主機、Will 的權限。
- 正式站 CustomNO 填寫完整度抽查（`docs\抽查-CustomNO填寫完整度_Production.sql`，退稅那條 session 出的，未跑）：結果決定 E 包報關單號是自動對應還是手動指定 BOL 為主。腳本已補 `USE CAPBARBELL`,結果存進同資料夾的 `抽查-CustomNO填寫完整度_Production_結果.txt`(空檔已建)。
- G 欄算法（Phase 4 待決 #3）已定案，不再待裁定：明細單價與金額照 PBSC 出口合同畫面的算法，免費樣品與品類 PDRF 的列不計入（Steve 2026-11-17；工作包 D §2.2）。比對腳本 `比對_G欄算法甲乙_2024.sql` 已於 2026-11-17 刪除。它先前前 3 段的結果：757 張 BOL，Excel 與 DB 都有 462、只在 DB 293、只在 Excel 2，EXPORT 發票 602 張；〔推導〕至少 5 個 CAP# 對到多張 BOL。`BOL_NO` 唯一性腳本 2026-11-09 已跑完，Phase 2 待決 #2 已結。
- A 包審查待決：H1（測試專案 App.config 寫死帳密）已解決，App.config 不進 git、只入庫範本；M2、M3 見待確認 CheckList 第 38 項。
- Phase 1 設計文件留在 `D:\Source Code\AEP\PBSC.C.AP\docs\` 不搬不複製，已照建議辦；commit SVN 時把 docs 資料夾一起帶上。

已不再列為裁定項（改為預設）：Phase 2 範圍只改工廠匯入；前綴 `C_PM_`；海運匯入 SGMV 不補進 CheckList（Phase 4 待決 #10 預設另開票）；工作量估算 B 欄寬由 Steve 自行調整。

## 5. 等外部回覆

- 會計，Prepayment／Debit Memo 六題：Q1 是 Phase 1 主體的設計前提。
- 會計，退稅三題：Q1 已於 2026-11-06 口頭回覆（Steve 轉述）：實務在收到退稅匯款時「借 指定銀行科目（NB 都用中國銀行）／貸 應收出口退稅」；Steve 暫選 (b) 申報時認列。原本待補「借 應收出口退稅」的時點與貸方科目、各出口公司的指定銀行科目；工作包 E 已不產生分錄（Steve 2026-11-17，待確認 CheckList 第 3 項），這幾項不用再等。Q2、Q3 在退稅清單「會計回覆」欄已有回覆（會計填寫，Steve 2026-11-06 確認）：Q2「要」入出口公司會計系統、收款貸方＝應收出口退稅，系統與進法、認列科目空白；Q3「科目不紀錄也不處理，只記錄在胖子表上」。使用者習慣等真正收到退稅款才回頭補齊前面作業的資料（已寫進 Phase 5 文件 §3.2、§3.3 與退稅清單 Q1 回覆欄）。
  - Prepayment 清單的「會計回覆」欄 2026-09-16 讀取時全部空白。〔查證〕之後沒有再讀。
- 會計，SGMV 付款給 Export 的做帳方式：Steve 先前說過要跟會計討論。這題不在上面兩份清單裡。〔查證〕兩份清單全文已讀。SGMV 的科目設定卡在這題。Export 公司那側的應收匯出已有現成做法（見 §6），開會時可拿它當起點問 AP 側怎麼配。
- Wendy：會計月份的起訖日。已提供 2025 年 7 月～2026 年 4 月（DEV 已寫入）；她給的週數不規則，所以不是固定 4-5-4，這題不用再問。還缺：2024 年 7 月～2025 年 6 月、2026 年 5 月以後；2024 年 1～6 月是從大胖子表分頁推的，順便請她確認。2026 年 5～10 月可從 2026 大胖子表推一部分，問她時附上請她勾：7 月 07-04～07-31、8 月 08-01～08-28 兩端都被前後分頁夾住〔查證〕；5、6 月之間的 05-23～05-29 那週和 9、10 月之間的 10-03～10-09 那週沒有出貨，看不出歸哪個月；10 月的結束日也看不出來。若每月 4～5 週，則 5 月 05-02～05-29、6 月 05-30～07-03、9 月 08-29～10-02〔推導〕。回覆後用 B 的資料腳本寫入（分工總表 §2.10、工作包 B T7）。
- Sarah（業務，2026-11-08 整理，各條預設值在對應文件待決表）：報表納入的 Payable 狀態與 Type（Phase 3 #4）、工廠型別只算 Factory_ExportCompany（Phase 3 #5）、匯出 Excel 或 CSV（Phase 3 #8）、收匯粒度（Phase 4 #11）、預計退稅日基準與 90 天依據（Phase 5 #5）、回退規則（Phase 5 #14）、2024 退稅紀錄要不要匯入（Phase 5 #16）、整包下載本期做不做（Phase 5 #10）；G 欄算法以 Steve 跑完腳本的結果請 Sarah 確認（Phase 4 #3）。
- 會計補答（Phase 5 #1、#2、#3、#12、#19）：認列分錄的時點與貸方科目、各出口公司指定銀行科目、出口公司會計系統與進法、轉內銷沖回、補登落在已關帳月的處理。
- Ellyn：申報批次與 BOL 的對應、入帳時 BOL 層實際退稅額的回填方式（Phase 5 #20）。2026-11-11 退稅 demo 已改成明細逐列輸入實際退稅金額，工作包 E 還沒照改（待確認 CheckList 第 51 項）。
- Sarah／會計（大胖子表 Z 與 AP 到期日要不要統一。Steve 2026-11-10 提議考慮把大胖子表的規則導入 AP，要跟使用者確認；事實見 §2，F 欄是週六那題已查證不用問）：① 表上 Z = 提單週的週六 + 天數 + 3，會落在星期二，「+3」是不是就是付款固定排星期二；② 「B/L 60」表上算 56 天、AP 算 60 天，B/L + 60 的工廠 AP 到期日比表上晚一週，實際應該照哪個；③ 若 AP 改成表上的規則，B/L + 60 的到期日提早 7 天、B/L + 28／+21 提早 3 天，付款挑單（依 Due Date 區間）與 Aging 天數跟著變，負責 AP 付款的同事能不能接受；④ 已匯入還沒付的工廠發票要不要一起改。四題已建成 Google 文件 [使用者確認清單 — 工廠貨款到期日](https://docs.google.com/document/d/1tAULNfMFrILIeasYCQ6wX3w05jYfWVcDu9Q7B13Wfj0/edit)，待 Steve 轉給使用者。結論出來前，AB 預設帶什麼先不定。
- Will：React 表格元件庫（Phase 3 #10）。
- IT／Steve：報表站網址、IIS 站台配置、HTTPS 憑證（Phase 3 #12，併入技術筆記 §八）。

## 6. 程式碼查證結果（尚未全部寫進方案C 文件的部分）

- Trading 發票匯入實際執行的是 `TradingInvoiceAgent_NorthAmerica`。〔查證〕
- `TradingInvoiceAgent.cs` 是死碼：在 InvoiceImporter Lib 搜尋 `new TradingInvoiceAgent()`，唯一一處位於 `AgentMgmr.cs` 被整段註解的區塊內（註解標 PBSCB-3915，2022-06-16，邏輯移至 `_NorthAmerica`）。〔查證〕
- `AgentManager` 的 Trading factory 對非北美回傳 null，Asia 側刻意留空；DebitMemo factory 的註解寫「EXPORT 的部分要等到有 Trading Company 加入 AP 系統才會導入」。這是 Phase 4 的實作落點。〔查證〕
- Trading 白名單：config `Trading.InvoiceType` 含 SGMV，但這個值在 `PBSCContext.cs` 第 39–44 行組成字串後沒有任何查詢使用（Lib 內只命中這幾行）；實際 Trading 清單來自 `Get_Trading_Invoice()` 的 `@TradingCompanyList`，由 `GetTradingCompanyList()` 從 PBSC `VENDOR`（VENDOR_TYPE='TRADING COMPANY'、ACTIVE、Visible）撈。SGMV 進不進 Trading 匯入取決於 PBSC VENDOR 表，不是 config。`AbstractInvoiceAgent` 的 Trading 型別常數只有 HKKW、HKLC-US、HKTYH 三家。〔查證，2026-11-06 修正；舊說法「config 白名單含 SGMV 所以會匯」不成立〕
- `OceanInvoiceAgent`（PBSCC-5558，2022-08-30）：海運費若 `PO_BOL.PAY_BY = Trading` 且 Trading 公司在寫死的名單 HKKW、HKTYH、HKLC-US 內，付款方設為該 Trading 公司的 Group。所以「Trading 公司當付款方」在 AP 有前例。〔查證〕
  - 名單內沒有 SGMV。若 ERP 中 SGMV 提單的海運費標記為由 Trading 付，這些費用目前會記到預設付款方。〔推導〕實際資料未查。
- 新增 SGMV 公司不影響現有匯入：廠商資料依公司分開存放；`AbstractInvoiceAgent.HasGroupId` 在 InvoiceImporter Lib 中搜尋不到任何呼叫點。〔查證〕
- BOL：`POInvoiceInfoEntity` 已帶 `BOL_NO`、`BILL_OF_LADING_DATE`、`EXPORT_COMPANY` 等欄位；PBSC 端有 `PO_BOL` 資料表；18 支 agent 各有一處 `payablemgmt.Create`，旁邊接著寫匯入歷史：多數 agent 用各自私有的 `SetImortHistory()`（16 檔），`GenerateImortHistoryData()` 只在零金額路徑與 GoFreight 兩支使用（8 檔）。〔查證，2026-11-06 修正；不影響 Phase 2 `WriteBOLMapping` 的落點〕
- 出口發票來源：方案C §四-1「全檔 grep 'EXPORT' 零命中」不精確，`PBSCContext.cs` 第 968 行 `GetCRDRExportInvoice()` 有 `TYPE IN ('CR-EXPORT','DR-EXPORT')`；精確說法是主清單 `GetImportInvoiceListByTemporarily()` 的 `[CHECK]` 聯集沒有 `TYPE='EXPORT'` 分支。`ExportInvoiceAgent.cs` 用錯欄位的累加在第 146 行（方案C 寫 143）。〔查證，2026-11-06〕
- Export 公司那一側的會計匯出已存在：`D:\Source Code\~SQL\Procedure\WenData\CAP_GET_WEN_DATA_BY_EXPORT_SGMV.sql`（科目 113001 應收帳款-出口／410001 銷貨收入-出口，客戶代號 SGMV）。缺的是 AP 這一側（SGMV 付款）的做帳方式。〔查證〕
- AP 的付款方公司清單來自 `DrKnowAll.GetCorporate()`（`Core_Group` 中 Type＝Corporate、Status＝1），有快取，新增公司後要刷新快取或重啟站台才看得到。〔查證〕

- 〔查證 2026-11-08〕大胖子表 B 欄 Trading Co. 的來源：`PO_BOL` 沒有此欄，走 `PO_BOL.BOOKING_NO = PO_HEADER.PO_NO` 取 `PO_HEADER.TRADING_COMPANY`；CAP# 對 `PO_BOL.EXPORT_REFERENCE`。詳 Phase 2 文件 §二、§四。
- 〔查證 2026-11-08〕出口報關單號在 PBSC 端：海關預錄單 `B_Customs_Declaration_Summary`（`CustomNO`、`CAPNO`、`BOLNO`）與 `_Detail`，PBSCB-4662 Yohan 做的 React 頁；Steve 2026-11-09 確認 `CustomNO` 即報關單號，比對取申報表报关单号前 18 碼；11/09 Dev 抽查（`docs\抽查-CustomNO填寫完整度_Dev.sql`）只有 24 筆測試資料、ETD 到 2025-04，看不出完整度，正式站版 `docs\抽查-CustomNO填寫完整度_Production.sql` 待 Steve 決定何時跑；Dev 看到 `CustomNO` 多半等於預錄單號、有 E 開頭格式，要在正式站驗證。出口公司代碼：AP 退稅畫面用 NBZH／TJZHJ，PBSC `PO_BOL.EXPORT_COMPANY` 沒有同名代碼，TJZHJ 與 `TJZYJ-E` 是不同家（Steve 11/09），兩家對應的 PBSC 代碼要問使用者。詳 Phase 5 文件 §2.6。
- 〔查證 2026-11-09〕2024 Excel（JAN～JUL）的 B/L Date 1,871 筆全是星期六，分頁月份按週切：JAN 4 週（2023-12-30～2024-01-20）、FEB 5 週（01-27～02-24）、MAR 4 週（03-02～03-23）、APR 4 週（03-30～04-20）、MAY 5 週（04-27～05-25）、JUN 4 週（06-01～06-22）、JUL 自 06-29 起；另有少數列放在較晚的分頁。原推導「週日起、週六止」已作廢：Steve 2026-11-09 定為集團 CAP 週次（週六起、週五止，每年 2/1 所在那週是第 1 週，= `dbo.fn_getYearWeekNo`），Excel 的週六是每週第一天，JAN 分頁是 CAP 2023 第 49～52 週。詳分工總表 §2.5、Phase 2 待決 #3。
- 〔查證 2026-11-08〕版控 `TABLE PO_BOL.sql` 主鍵 `BOL_NO` 單欄。〔查證 2026-11-09〕Steve 在資料庫執行 `docs\SQL\已完成\檢查_BOL_NO是否全域唯一.sql`：主鍵 `PK_PO_BOL` 是 `BOL_NO` 單欄叢集唯一索引；56,671 筆、唯一 BOL_NO 56,671、BOL_NO＋EXPORT_COMPANY 唯一 56,671，去空白不分大小寫後也沒有重複；EXPORT_COMPANY 空白 2,309 筆。刪除備份表 `PO_BOL_DELETE` 125 筆裡有 99 個 BOL_NO 跟現行 `PO_BOL` 同號，代表 BOL 刪掉後同號會再建；`PO_INVOICE_HEADER` 有 461 筆、`PO_FACT_PO_HEADER` 有 88 筆引用的 BOL_NO 在 `PO_BOL` 找不到。資料庫欄位比版控建表腳本多，含 `PAY_BY` varchar(10)、`ImportCompany` varchar(20)、`CustomDutyVendorNo` varchar(50)。`比對_G欄算法甲乙_2024.sql`（2026-11-17 已刪除，G 的算法已定案）當時內含 2024 Excel 1,881 列（457 個 CAP#，一列一張工廠 PO，比對時依 CAP# 加總）；BOL 抓取範圍 2023-12-01～2024-07-31，未套文中匯入的三個篩選（EXPORT 發票 Closed、排除 FREE_SAMPLE、BOL 非 Canceled），差異看得到時再加。

## 6.5 退稅清單幾句話的出處（2026-11-06 Steve 追問後查證）

- 「預計退稅日期 = 付款日 + 90 天」：來自大胖子表 T 欄公式 `=Z+90`，Z 欄是「出口起算付款日」（B/L Date + 工廠付款條件天數 + 3），不是實際付款日（AC 欄）。清單裡原寫「付款日」不精確，11/06 已改為「出口起算付款日」並註明 90 天依據待確認（Google 文件與方案C md 都改了）。〔查證〕
- 「以提單為單位申報，同一票不同工廠的紙本發票要全部收齊才能申請退稅」：來自 Sarah 的 `From Sarah\大胖子表邏輯.xlsx` 第 11 列原文。〔查證〕
- 「從出貨到實際收到退稅款，可能橫跨數個月」：不是使用者說的，是從大胖子表 JAN／FEB 工作表算 B/L Date 到實際退稅日期的天數推出來的（中位數約 65 天，最長約 178 天）。〔推導〕
- 會計系統（Steve 2026-11-06）：QuickBooks 只有美國公司在用；NBZH、HKKW、SGMV 等亞太公司各有自己的會計系統。退稅清單 Q2 原寫「進總帳（QuickBooks）」不適用於出口公司，11/06 已改成問「要不要入出口公司的會計系統、哪一套、怎麼進去」（Google 文件 Q2 標題、現象、問題、附表，以及方案C md §6.2、§八 #2 都改了）。

## 7. 給 Claude 的操作備註

- **session 分工（2026-11-09 起）**：主 session（Payment Mgmt）負責協調、改分工總表與交接摘要、判讀 Steve 貼回的查詢結果；A、B、D 三包各開一條新 session，開在 `D:\WT\PBSCB-XXXX\<包>\`，只改自己的 worktree；C、E 在 Will 的機器上做。原本的「PMTM — Phase 1 預付款」「PMTM — Phase 5 退稅」兩條 fork 已封存，不再使用。

- 改 Google 試算表：用 Google Sheets 連接器（API）。`autoResizeDimensions` 對帶篩選鈕的中文標題會算得太窄，要補寬到標題完整（仍不超過 200）。
- 改 Google 文件：有 Google Docs 連接器時用連接器。用瀏覽器點擊座標加表格列或條列，先前多次把文字誤打進正文。
- 在 Google 文件插入本機圖片：API 的 insertInlineImage 只收公開 URL，不可行。可行做法（2026-11-06 驗證）：用 Claude in Chrome 開文件，點到目標段落按 End、Enter 空一行；用 JS 在頁面臨時建一個 `input[type=file]`，用 file_upload 工具把 PNG 放進去，再用 JS 從該 input 取 File、對 `iframe.docs-texteventtarget-iframe` 的 contenteditable 派送帶 DataTransfer 的 paste 事件，圖就貼進游標處；最後移除臨時 input，用 Docs API 刪舊表格。
- Steve 的 Google 試算表格式準則（凍結標題列、欄寬上限 200、每個頁籤加篩選器）已寫在 BQL Project 指示與 `google-file-standards` skill。
- 估算只放在 CheckList 試算表的「工作量估算」頁籤，交付文件內不寫估算數字（doc-conventions §5）。

## 8. 建議的下一步

- 五包已派工（2026-11-09）：各包 session 在 `D:\WT\PBSCB-XXXX\<包>\` 開，照工作包實作；各包回報的待決事項彙整在各工作包附錄與 Steve 的決定清單。
- Phase 2～5 文件的待決表 2026-11-08 已加「預設／處理方式」欄：預設值可直接開工，誰覺得不對再推翻；§4 只剩 Steve 才能給的，§5 是要問別人的。
- 方案C 回寫已完成（Google 文件 §十）；Phase 2 文件 §4.2 匯入歷史描述與 §九 Trading 白名單那句也已修正。
- 開發環境技術筆記 §八 的 5 項要 Steve 補（SVN 位置、DEV 資料庫、建表流程、Node／部署、Will 權限）。
