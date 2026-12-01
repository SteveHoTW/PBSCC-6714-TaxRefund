# 技術筆記：Payment Mgmt 開發環境

> 最後修訂：2026-11-23 15:56

- **已過時（2026-11-23）：** 本文照 2026-11-06 的舊架構寫（大胖子表與退稅做在 AP 系統）。架構調整後 C、E 改做在 PBSC，開發環境以 `D:\Claude Cowork\BQL\Payment Mgmt\docs\PBSCC-6709\PBSCC-6709_分工總表.md` §2.12 為準；§六、§八與「Phase 5 放 AP」的說法都不適用。§二、§三 的 AP 系統建置方式仍可參考。
- **用途：** 給第一次接 Payment Mgmt（大胖子表系統化）的工程師建置開發環境。目前對象是 Will（Phase 3 大胖子報表、Phase 5 退稅）。
- **上位文件：** `交接摘要-PaymentMgmt.md`（專案現況與文件索引）、Google 文件「Payment Mgmt — 方案C 設計基礎與 AP 現況盤點」（https://docs.google.com/document/d/1hXx-972Kvm21iupjQsZlR2alAhfYXTx48d5XwyJdRpU/edit，設計基礎，唯一版本）。
- **查證基準：** 2026-11-06 讀 Steve 本機 `D:\Source Code\AEP\` 底下各 repo 的 `CLAUDE.md`、`.sln`、`.csproj`、設定檔鍵名與 DLL 版本。另一台機器的路徑可能不同，但相對位置要一樣（見 §1）。
- **標記：** ✅ = 已讀檔確認；◻ = 未確認，要問 Steve 或自己查。
- **本文不含**任何連線字串、帳密、主機位址。這些在各專案的設定檔裡，由 Steve 當面交付。

---

## 一、要取得的原始碼

✅ AP 系統的 solution 以**相對路徑**引用鄰近資料夾的專案，所以整個 `AEP\` 工作區要一起取出，且資料夾名稱不能改。

| 資料夾（相對 `AEP\`） | 內容 | 本案用途 |
|---|---|---|
| `PBSC.C.AP\` | AP 系統：五層類別庫（InterfaceLayer／Models／BLL／DAL／DI.Agent）＋ `APWebSite`（WebForms 網站）＋ 兩個 TestConsole | Phase 5 退稅頁籤與新資料表放這裡；Phase 3 的入口 Button 與 token 發放端點放 `APWebSite` |
| `InvoiceImporter\` | 發票匯入批次程式（console）與 Lib、MSTest 整合測試、`ManualVersion` 臨時執行器 | Phase 4（工作包 D）改這裡（Steve 負責）；Will 只需要知道資料是從這裡進 AP 的 |
| `PBSC.C\` | `AEP.PBSC.C.*`：Core_Group／Core_Party／GroupMapping 等共用模型與管理類別 | 唯讀依賴 |
| `Common\` | `AEP.Common.*`：使用者、群組、角色管理、`IActionResult` 等 | 唯讀依賴；Phase 3 驗角色會用到 |
| `Template\` | `AEP.Templates`：`AbstractRepository`、DrKnowAll 快取基底 | 唯讀依賴 |
| `Compulsion\`、`Log\` | `AEP.Compulsion`、`AEP.Utilities`、log4net 客端 | 唯讀依賴 |
| `WebAPI\` | `AEP.ClientAPI.Core`、CommentCentral／DocumentationCentral 的 WebAPI | Phase 3 新 WebAPI 專案的慣例範本 |
| `SSO\` | `AEP.Core.SingleSignOn.sln`：SSO 五層＋ `AEP.SSO.WebAPI`、`YAEP.Security.SSO.WebApi` | Phase 3 token 驗證要打的端點（Authenticate／Check）在這裡 |
| `External_DLL\` | 沒有原始碼、只有 DLL 的依賴（`AEP.Core.SSO.*`、`AEP.Data.ORM.Dapper`、`CAP.*`、`DocumentationCentral.ClientAPI` 等） | 建置必需 |

✅ 以上這些資料夾都在 SVN 工作複本內：Steve 本機的工作複本根目錄是 `D:\Source Code`，對應 SVN 的 DEV 庫，路徑 `AEP/<資料夾>`（2026-11-09 讀 `.svn` 確認）。另外 `PBSC.C.AP`、`InvoiceImporter`、`PBSC.C` 三個在本機另有 git（沒有設遠端），開發時用 git 分支，上線後才 commit SVN。

◻ **要問 Steve：** Will 要取出整個 `AEP/` 還是只取需要的資料夾、SVN 帳號權限，以及本機 git 與 SVN 之間怎麼同步。團隊慣例是 QA 測完上線後才 commit 到 SVN（見 `交接摘要-PaymentMgmt.md` 與 project memory），開發期間的版本只在各人本機。

---

## 二、工具鏈

| 項目 | 事實 | 備註 |
|---|---|---|
| 框架 | ✅ .NET Framework 4.6.2（AP 五層與 Importer Lib 的 `.csproj` 都是 `v4.6.2`） | 要裝 4.6.2 Developer Pack |
| 專案格式 | ✅ 全部是 classic .csproj（`packages.config`、逐檔 `<Compile Include>`） | **`dotnet build` 不能用**；新增原始檔要手動加進 `.csproj`，否則不會編譯 |
| 建置指令 | ✅ `nuget restore <sln>` → `msbuild <sln> /p:Configuration=Debug`（VS Developer Command Prompt 的 msbuild） | 兩個 repo 的 `CLAUDE.md` 都有寫 |
| Visual Studio | ✅ `AEP.PBSC.C.AP.sln` 檔頭是 VS 2015 格式；`InvoiceImporter.sln` 是 VS 2019 格式 | 用 VS 2019 以上開都可以 |
| UI 框架 | ✅ Ext.NET **2.5.2**（`APWebSite\Bin\Ext.Net.dll` 檔案版本 2.5.2.10682），`Web.config` 內有 `licenseKey` | 不要動 licenseKey；Phase 5 頁籤照既有頁面寫法即可，不需另外安裝 |
| 網站執行 | ✅ F5 `APWebSite` → IIS Express，port 10355（寫死在 `.sln`），預設頁 `LoginPage.aspx` | 網站是 WebSite 專案，沒有 `.csproj`，由 ASP.NET 在第一次請求時就地編譯 |
| 測試 | ✅ AP 沒有單元測試框架；兩個 TestConsole 是一般 console。Importer 有 MSTest 整合測試（有真實副作用） | 見 §四 |
| Node.js | ✅ Steve 機器上有 Node v24；AP 工作區內**沒有任何** npm／bundler／前端元件庫 | Phase 3 React 站從零建，Node 版本與部署方式待定（見 §六） |
| SVN 命令列 | ✅ Steve 機器沒有 svn CLI | 用 TortoiseSVN 或 VS 外掛 |

---

## 三、AP 系統（`PBSC.C.AP`）怎麼建、怎麼跑

先讀 ✅ `PBSC.C.AP\CLAUDE.md` 與 `PBSC.C.AP\APWebSite\CLAUDE.md`，以下只摘本案會踩到的。

### 3.1 建置與輸出

- 開 `AEP.PBSC.C.AP.sln` 建置整個 solution。網站只看 `APWebSite\Bin\` 裡的 DLL，任何類別庫改完都要重建，solution 會依序把輸出複製進 `Bin\`。
- 鄰近 repo（§一）沒有放在正確相對路徑時 solution 載入會失敗。

### 3.2 設定檔分三層

✅ `Web.config` 只用 `configSource=` 引用，環境值在：

- `Web_dbconn.config`：連線字串。有 `AEPConnectionString`（AEP 資料庫，C_AP_*、Core_* 表）與 `ESConnectionString`（capbarbell 資料庫，PBSC 來源系統）；另有 `.PRO` 後綴的正式站版本與 `.TSOrder` 版本並列在同一檔，**正式站的不要拿來開發**。
- `Web_appsetting.config`：`<appSettings>`，鍵名含 DocumentationCentral／CommentCentral／SSO API／Authentication 站台 URL、OAuth callback、`APLockType` 等。
- `Config\email.xml`：寄信設定。
- `Web_appsetting.config.20250225` 是備份快照，不要改。

◻ **要問 Steve：** DEV 資料庫的帳號申請方式；兩個連線字串對應的 DEV 資料庫名稱。

### 3.3 登入、Session 與快取

- ✅ 所有內部頁面繼承 `App_Code\Base\PageBase.cs`，`Page_Init` 會用 SSO token 驗身分；新頁面照這個繼承，不要自己寫登入檢查。
- ✅ 使用者狀態不放 `Session[...]`，放 `App_Code\Cache\DrKnowAll.cs` 的記憶體快取；`Module\Web.config` 把頁面設成 `enableSessionState="ReadOnly"`。
- ✅ 參考資料快取（Group、Vendor、ChartOfAccount、CashAccount 等）也在 DrKnowAll，改了基礎資料要呼叫 `cacheReload.ashx` 或重啟站台才看得到。付款方公司清單 `DrKnowAll.GetCorporate()` 同樣有快取（Phase 4 新增 SGMV 時會遇到）。

### 3.4 新增一個實體要碰五個專案

✅ 順序：`Models`（model＋enum）→ `InterfaceLayer`（`I{X}Manager`／`I{X}Repository`／`I{X}Parameterize`）→ `BLL`（`{X}Manager`、`{X}SearchParameters`）→ `DAL`（`{X}Repository : AbstractRepository<T>`）→ `DI.Agent\factories\APObjectFactory.cs` 註冊並加 `Create{X}Manager()`；每個專案的 `.csproj` 都要加 `<Compile Include>`。所有層的回傳都是 `IActionResult<T>`，不用例外跨層。

Phase 5 的退稅資料表、Phase 2 的 BOL 表都走這條路。方案C 定案這些新表放「新模組」；新模組是獨立專案還是加在既有五層內，見 `Phase2_BOL資訊導入_實作細節.md` §八與各 Phase 文件的待決事項。

### 3.5 Ext.NET 頁面怎麼加

✅ 新頁面：`Foo.aspx` 用 `MasterPageFile="~/Layout/Layout_ExtNet.master"`，`.aspx.cs` 的類別繼承 `AEP.PBSC.C.AP.Web.UI.PageBase`；掛到主畫面是在 `Module\AccountsPayable\APMgmt.aspx` 的 `MainTabPanel` 加一段 `<ext:Panel>` ＋ `<Loader Mode="Frame">`。最乾淨的 CRUD 清單頁範本是 `ChartOfAccountMgmt.aspx(.cs)`，附件機制在 `Module\Public\AttachMgmt.aspx`。WebSite 專案新增頁面**不需要改任何專案檔**。

---

## 四、InvoiceImporter（Will 只需知道，不需改）

- ✅ `PBSC.C.AP.InvoiceImporter.exe` 一執行就對 `App.config` 指向的環境跑完整匯入，會寫 Payable、import history、發 Skype 通知，**不要隨手執行**。`App.config` 內正式與 DEV 的區塊靠註解切換，看結論前先確認哪一塊是生效的。
- ✅ 單筆重現的標準做法：`Program.cs` 裡設 `AssignedBOLNumber`／`AssignedInvoiceNumber`，或 `AgentMgmr.Execute(bolNo, invoiceNo)`；`ManualVersion` 專案是直接改 `Program.cs` 的臨時執行器。
- ✅ 三個資料來源：AEP 資料庫（`AEPConnectionString`）、capbarbell 資料庫（`Cap_PBSC`）、本機 SQLite 執行紀錄（`LocalConnectionString`，路徑寫死在 `App.config`，換機器要改）。
- ✅ Lib 資料夾內有檔名後綴奇怪的備份檔（如 `TradingInvoiceAgent_NorthAmerica.cs.用於處理…`、`App.config.Steve`、`Program.cs.Steve開發用`），刻意不在 `.csproj` 內，不要加進去、不要誤讀成現行版。
- ✅ `PBSC.C.AP.Synchronization.Lib` 在磁碟上但不在 `InvoiceImporter.sln` 內。
- ✅ 部署副本有兩處，都在 `D:\Source Code\Deployment_Folder\`：`YAEP\PBSC.C.AP.InvoiceImporter\`（匯入程式本體，exe＋Lib＋相依 DLL）與 `TaskServiceAssembly\SyncAPInvoice\`（只放 Lib，版本比 YAEP 那份舊）。改 Importer 只更新 YAEP 那份，TaskService 那份不要一起換。
- ✅ 部署副本裡的 `AEP.PBSC.C.AP.*`、`AEP.Common.*` 等相依 DLL 是 2021～2022 年的舊版，原始碼建出來的同名 DLL 內容已不同。部署時只換 `PBSC.C.AP.InvoiceImporter.Lib.dll`，不要把建置輸出整包複製過去；設定檔也不要用本機 `App.config` 覆蓋，本機的業務開關值是測試用的。

---

## 五、資料庫

- ✅ AP 這側：AEP 資料庫，表前綴 `C_AP_*`（Payable、Payment、Journal、Close…）與共用 `Core_*`（Group、Party、Item…）。
- ✅ 來源這側：capbarbell 資料庫（PBSC），有 `PO_BOL` 表（`BOL_NO`、`BILL_OF_LADING_DATE`、`EXPORT_COMPANY`…），Importer 從這裡讀。
- ◻ 新表用 `C_PM_` 前綴。AP 這邊要用的（工作包 D 的 `C_PM_ExportInvoiceFactory`）建在 AEP 資料庫，不改 `C_AP_Payable`；會計月份表（工作包 B）與退稅的表（工作包 E）建在 CAPBARBELL。預設（可推翻）：誰負責的 Phase 誰寫建表腳本，檔名沿用 `D:\Source Code\~SQL\~Table\` 的 `TABLE <表名>.sql` 慣例並放在該資料夾，上線後隨程式一起 commit SVN；DEV 上由負責人自己建，沒有建表權限的請 Steve 代建。
- ✅ 查正式站資料前要先跟 Steve 講（會留稽核紀錄）。

---

## 六、Phase 3 特有：WebAPI 與 React

- ✅ AP repo 內**沒有**任何 WebAPI 專案。方案C §6.3 建議新 API 放 `PBSC.C.AP\WebAPI\` 底下，與 `AEP.PBSC.C.WebApi` 平行，沿用 `AbstractHttpClient` ＋ RestSharp 慣例（範本在 `WebAPI\` repo）。
- ✅ SSO token 目前存在伺服器端 DrKnowAll 記憶體，不出瀏覽器；React 端要拿 token 需新增「換 token」端點，API 從 `Authorization` header 取值，不能依賴 ASP.NET Session。現有 JWT 的到期時間設為當下、secret 寫死（方案C §四-5），不能直接沿用。
- ✅ 現行報表層沒有任何授權檢查；角色檢查在 `PayableMgmt.aspx.cs` 被寫死繞過、公司隔離邏輯被整段註解（方案C §四-3）。已定調：入口 Button 依角色顯示 ＋ API 每端點驗 token 角色，雙層皆備；報表為 Trading＋Export 全覽，不做公司隔離。
- ✅ React 站零基礎：沒有 npm、bundler、元件庫、部署腳本。
- ◻ **待定：** Node 版本、建置工具、部署主機與路徑、是否與 API 同站台。這些寫進 `Phase3_大胖子報表功能_實作細節.md` 的待決事項。

---

## 七、文件與協作位置

- 專案資料夾：`D:\Claude Cowork\BQL\Payment Mgmt\`（Steve 本機）。`docs\` 內有交接摘要、方案C、各 Phase 實作細節、兩張流程圖；`From Sarah\` 是使用者提供的原始 Excel。
- Google 雲端硬碟資料夾：Work > Project > BQL > Payment Mgmt。進度主版是試算表「Payment Mgmt — 階段規劃 CheckList」（總覽、CheckList、已定調備忘、工作量估算四個頁籤）；會計兩份確認清單是 Google 文件，會計直接在上面填。
- 規則：估算數字只放試算表的「工作量估算」頁籤，交付文件內不寫；項目名稱在 CheckList 與工作量估算兩個頁籤靠名稱對應，改名要兩邊同步。
- ◻ Will 需要的權限：雲端硬碟資料夾編輯權、JIRA 專案、DEV 資料庫帳號、SVN 帳號。

---

## 八、待 Steve 補的項目

| # | 項目 | 為什麼需要 |
|---|---|---|
| 1 | SVN 取出範圍、帳號權限、與本機 git 的同步方式（主庫位置已查到，見 §一） | §一；Will 第一天就要取碼 |
| 2 | DEV 資料庫名稱與帳號申請 | §3.2、§五 |
| 3 | 新表建在 DEV 的流程（誰建、腳本放哪） | §五；已填預設，Steve 不必回 |
| 4 | Node 版本、React 部署主機 | §六 |
| 5 | Will 的雲端硬碟、JIRA、SVN 權限 | §七 |
