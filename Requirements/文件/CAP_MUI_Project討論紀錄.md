# CAP MUI Refactoring Project 討論紀錄

> 最後修訂:2026-11-06 18:55

- 用途:Claude 桌面版 Project「CAP MUI Refactoring」刪除前,留存三段對話裡沒有寫進既有文件的內容,並對照目前程式碼,標出哪些結論已經過時。
- 資料來源:Project 設定檔與三段對話的本機紀錄(2026-11-06 讀取);目前程式碼取自本機 `D:\git` 底下四個專案(2026-11-06)。
- 標示方式:未標註的句子都直接取自對話紀錄、設定檔或程式碼;由這些推出、沒有直接驗證的標〔推導〕。第 3、4 節記的是「當時對話的結論」,結論現在是否仍成立看第 5 節。
- 時間:一律台灣時間。

## 1. Project 基本資料

- 名稱:CAP MUI Refactoring
- 建立:2026-05-23 16:19;設定最後更新:2026-06-10 15:17
- Project 指示(原文):
  - 重構 CAP MUI
  - 統一專案的共用元件
  - 嚴禁在未允許情況下對 git 做會異動的指令
- 掛載的資料夾:
  - `C:\Users\user\Documents\Claude\Projects\CAP MUI Refactoring`(檔案已搬到 `D:\Claude Cowork\CAP MUI Refactoring`)
  - `D:\git\BuyingAnalysis-Frontend`
  - `D:\git\ContainerArrangement-Frontend`
  - `D:\git\OrderProcessor`
  - `D:\git\CustomsDeclaration-Frontend`
- 沒有排程工作或 artifact 綁在這個 Project 上(查 Project 所在資料夾的 `scheduled-tasks.json`、`artifacts.json`,沒有引用此 Project 或三段對話)。

三段對話:

| 對話 | 期間 | 主題 | 產出 |
| --- | --- | --- | --- |
| A:CAP MUI analysis and refactor | 2026-05-23 16:22 ~ 06-16 18:38 | 盤點、急迫性分級、分支整合、四個問題的 Q&A | 盤點報告兩份、急迫性分級三份、Q&A 記錄 |
| B:CapMUI development guidelines | 2026-06-10 14:09 ~ 14:47 | 開發手則大綱與起手三章 | 手則 CH0、CH1、CH8 |
| C:了解文件關聯性 | 2026-06-16 18:10 ~ 18:14 | 三份急迫性分級 Excel 的關係 | 無 |

## 2. 文件清單與先後關係

| 檔案 | 日期 | 來自 | 內容 |
| --- | --- | --- | --- |
| `CAP_MUI_盤點報告_第一階段.docx` | 05-23 | A | 只看 CA 的 CapMUI 元件全貌 |
| `CAP_MUI_盤點報告_驗證補遺.docx` | 05-23 | A | 第一階段漏列的次要元件與型別 |
| `CAP_MUI_急迫性分級報告.xlsx` | 05-23 | A | CA + BA,27 個問題分 P0/P1/P2 |
| `CAP_MUI_急迫性分級報告_v2補遺.xlsx` | 06-10 | A | 加入 CD、OP 後的修正 |
| `CAP_MUI_重構_QA_記錄.docx` | 06-16 18:12 | A | 四個問題的 Q&A |
| `CAP_MUI_急迫性分級報告_v3分支整合.xlsx` | 06-16 18:37 | A | 對照 capMUI repo 分支,修正前兩版;含 CD init 後更新 |
| `CapMUI_開發手則_CH0/CH1/CH8_*.md` | 06-10 | B | 手則起手三章 |

- 三份急迫性分級是同一份報告的三版,後一版修正前一版:v1 只看 CA、BA;v2 補遺加入 CD、OP;v3 對照 capMUI repo 的 master/v0/v1/v2 分支,逐條推翻前兩版的部分判斷。以 v3 為準,v3 的「修正前報告」頁籤列出被推翻的判斷。這是對話 C 的結論。
- Q&A 記錄比 v3 最後一次更新早,Q4 的結論後來被修正,見 4.2。
- v1、v2 補遺兩份 Excel,在對話產出資料夾與 Project 資料夾的檔案雜湊不同,但逐格比對儲存格內容完全相同,差異來自 Excel 重新存檔。其餘檔案雜湊相同。

## 3. 需求與範圍的決定

以下是你在對話中做的選擇,依時間排列。選項題的完整問答在 `對話原文\選項題問答.txt`。

- **2026-05-23 開案**:目標是「針對現有 React 專案裡使用的 CAP MUI 分析和重構,建構出更完整、擴充性更高的 CAP MUI」。起始專案選 CA;重構目標四項全選(統一 API 介面、提升擴充性、改善型別定義、效能優化);CapMUI 存放位置選「不確定,需要先探索」;第一步選「盤點現有元件」。
- **2026-05-23 急迫性分級**:要求依修改急迫性分三級全面掃描,提出改善建議並加入修改風險評估。急迫性主軸選「破壞性/產品 bug 風險」;範圍選同時掃 BA;建議內容選程式碼前後對照、重構步驟與進度拆解、受影響檔案清單;輸出選 Excel。
- **2026-05-23 手則方向**:讀者四種全選(新人、Code review 者、CapMUI 內部維護者、業務開發者);詳細程度選「體系性(多章節)」;重構過渡期選「不要,只寫未來理想狀態」;下一步選「先提架構建議,不寫手則本身」。
- **2026-06-10**:手則改到另一段對話討論;主對話專注在改善主題。
- **2026-06-10 加入專案**:能取得的資源選「其他 React 前端專案」;想要的產出選三項:更新急迫性分級報告、未來架構建議、各專案自行加的改動中值得收回的部分。之後加入 CD 與 OP。
- **2026-06-10 手則對話**:章節由 Claude 規劃;格式選 Markdown;定位選「開發團隊內部規範」;CH0 至 CH10 的大綱確認照寫。
- **2026-06-16**:你提出 capMUI repo 本身有 master/v0/v1/v2 多個分支,要先釐清是否整合,產出 v3。接著問了四個問題:v1 改名 main、CA 怎麼回到 submodule、完整影響範圍、日後是否續用 submodule,產出 Q&A 記錄。之後你 init 了 CD 的 submodule,要求更新報告,v3 新增「CD init 後更新」頁籤。

## 4. 只在對話裡、沒有寫進文件的內容

### 4.1 手則的撰寫原則(2026-05-23,對話 A)

查證方式:在手則 CH0、CH1、CH8 三個檔以「同心圓」「規範必有出處」「一條規則」「Airbnb」「理想狀態」搜尋,都沒有出現。手則目前只有這三個檔。

- **結構**:採「同心圓」,以業務開發者最常用的內容為中心,越外圈越是特定角色才用;每種角色有自己的入口頁,共用底層規範。
- **六條原則**:
  1. 規範必有出處:每條規則對應一個盤點出的真實問題,例如「Props 必須 export」對應 P1-01。
  2. 一條規則只說一件事,小節標題就是規則本身。
  3. 正確與錯誤的寫法並列示範。
  4. 能用 ESLint 或 TypeScript 自動檢查的規則優先,並標明由 lint 執行;人只需要記 lint 抓不到的規則。
  5. 明確分層責任:Components 不依賴 Cap、Cap 不依賴外層專案、外層不繞過 index 直接引用內部檔案。
  6. 給 PR 檢查清單,而不是純文字段落;每一項對應到規範章節。
- **不寫進手則的內容**:設計歷史(放附錄的 ADR)、CA/BA 的業務邏輯、MUI 官方文件已寫的內容、尚未實作的功能。
- **參考範例**:Material UI Contributing Guide、Chakra UI 的 Style Props 規範、Radix UI 的 Component Design Principles、Airbnb JavaScript Style Guide。
- **起手章節**:當時建議先寫「PR 檢查清單」。手則對話 B 後來改從 CH0、CH1、CH8 起手,CH8 定為「已知問題與重構路線圖」。
- **讀者定位**:對話 A 選四種讀者都要照顧;對話 B 選「開發團隊內部規範」。兩段的選擇不同,之後續寫手則時要先定一個。
- **手則進度**:對話 B 結束時,CH2 到 CH7、CH9、CH10 只有大綱,沒有內文;當時建議下一章寫 CH4(Props 與 API 設計準則)。

### 4.2 對 submodule 的結論後來改了(2026-06-16,對話 A)

- Q&A 記錄的 Q4(06-16 18:12)寫:不推薦續用 submodule,建議改成 npm package;過渡期先回到 submodule。
- 同日稍晚 CD init 完成後,對話的結論改為:BA、CD 規矩使用 submodule 都沒出問題,真正的問題是脫離 submodule 的習慣和沒人同步;改 npm 不再是必要選項,只要 CA、OP 回到 submodule,再加上同步提醒與 `.gitattributes`。
- v3「CD init 後更新」頁籤有寫「Submodule 機制本身沒問題」,但 Q&A 記錄沒有更新,兩份文件的結論不一致。以較晚的 v3 為準。

### 4.3 對話結束時的下一步(2026-06-16,對話 A)

- 四個候選選項與推薦順序,已寫在 Q&A 記錄的「綜合建議」,這裡不重複。
- 只在對話裡的是執行狀態:對話結束時,四個選項都還沒有開始做。

### 4.4 操作備註

- Cowork Project 加了資料夾之後,已經開著的對話不會自動看到,要在該對話的 Working folders 另外加;新開的對話才會繼承 Project 的資料夾。
- 對話 C 讀 v3 Excel 時,檔案正在 Excel 開啟中,讀到的是存到一半的狀態。2026-11-06 重新讀取,檔案完整、可正常開啟。

## 5. 結論與目前狀態對照(2026-11-06)

查證方式:四個專案的 capMUI 程式碼直接讀檔;submodule 指向讀各專案的 git 設定與遠端分支。表中只列這次有查的項目,P0-05 等其他項目沒有重查。

| 項目 | 報告當時 | 2026-11-06 |
| --- | --- | --- |
| BA 的 capMUI | submodule,v1 的 5061484 | submodule,v1 的 97989d7 |
| CD 的 capMUI | submodule,v1 的 f97eff8 | submodule,v1 的 c649f94 |
| CA 的 capMUI | 2025-12-24 轉成一般資料夾(7f7d18b) | 仍是一般資料夾 |
| OP 的 capMUI | 2026-01-27 改名後直接內含(d90fa56) | 仍直接內含 |
| P0-02 token 沒放在 header | 四專案都有 | 四專案都還在 |
| P0-03 BOL 階段誤用 PO 的 API | 四專案都有 | 四專案都還在 |
| P0-04 capMUI 反向引用外層設定 | CA、BA 有,OP 沒有 | 四專案都已沒有 |
| P0-06 兩個同名 DateFormat 格式不同 | 四專案都有 | 四專案都還在 |
| verticle 拼字 | 20 處 | BA、CD、CA 各 16 處,OP 15 處 |

- **v1 分支在報告之後又多了四筆**:0e6b701(tracer 加 try/catch)、c649f94(外層載入設定後注入給 capMUI)、8685dba 與 97989d7(BLTWCP-2572 移除固定 token 的 build-time 後備值)。
- **P0-02 的現況**:`fetchVendors` 把含 token 的 `auth()` 展開進 body;`fetchPOStage`、`fetchBOLStage` 把 `auth()` 當 `axios.post` 的第二個參數,也就是 body。所以 token 還是沒有放進 header。BLTWCP-2572 改的是 token 的來源,沒有改這個寫法。
- **P0-04 的現況**:四個專案的 capMUI 原始碼裡都已經搜不到 `envConfig` 與 `getConfig`,改由 `runtimeConfig` 接收外層注入的設定。〔推導〕這是 c649f94 與 BLTWCP-2572 帶進來的,不是依 v3 的整合策略做的。
- **P0-06 的現況**:`Cap/Utils.tsx` 的 `DateFormat` 回傳 MM/DD/YYYY,`Components/Utils.tsx` 的回傳 YYYY/MM/DD,四個專案都一樣。v1 Excel 的改善建議是「與 PM 確認應該是哪種格式」,這件事沒有結論。
- **報告沒有涵蓋的部分**:
  - 除了報告的四個專案,AmazonSPA-Frontend 與 apReport 也以 submodule 引用 capMUI。AmazonSPA 指向 2035e44(2024-03-18),位在 master、v1、v2 共同的早期主幹上,比 v1 最新落後 58 筆;apReport 的 master 與 release 都指向 master 分支的 a1a6632(2024-04-11),比 v1 最新落後 47 筆。
  - 2024-04 曾試過把 capMUI 做成 npm 套件:套件名 `cap-mui`,由 tonym.twcp 發布在**公開的** npm 套件庫,共 5 個版本(0.36.0 至 0.40.0,2024-04-03 至 2024-05-13);原始碼在公開 repo bltwcp/cap-mui(4 筆 commit,和 capMUI 沒有共同歷史)。BA 與 AmazonSPA 各有一條 `cap-mui` 分支依賴它,兩條都沒有併進 main;六個前端目前的 package.json 都沒有依賴它。公開 repo 的所有版本中,token 欄位都是空值;npm 上的套件內容還沒有檢查。這和 Q&A 記錄 Q4 建議的 npm 方向是同一條路。
  - GitHub 的 bltwcp-cap 組織另有一份 capMUI,v1 停在 5061484(2025-06-16),是 bltwcp 那份的舊副本,沒有自己獨有的 commit。目前以 submodule 引用 capMUI 的 BA、CD、AmazonSPA-Frontend、apReport,都指向 bltwcp 那份。
- **v3 整合策略的執行狀態**:
  - Step 1 沒做:bltwcp 的 capMUI 仍有 v0、v2 分支。
  - Step 2 沒做:四個原版 bug 都還在,見上表。
  - Step 3、4:〔推導〕v1 之後的四筆 commit 訊息都與 Grid 編輯、Report version 無關,應該沒做。
  - Step 5 已做到某個程度:CD 已從 f97eff8 更新到 v1 的 c649f94,目前比 v1 最新落後兩筆。
  - Step 6 沒做:CA、OP 仍直接內含 capMUI。
  - Step 7 沒做:capMUI v1 的根目錄沒有 `.gitattributes`。
  - Step 8 沒做:BA 在 97989d7、CD 在 c649f94,不是同一個 commit。

## 6. 方向決定(2026-11-06,Project 封存後)

- **決定**:2026-08-07 確認的「CA 的 CapMUI 是本 repo 專用、可直接修改、不需同步」作廢。你說明那是依當時的資料和討論得到的結論;現在分岔越來越嚴重,改為先定大方向並止血。
- **大方向(擬)**:
  - capMUI 只留一個來源:bltwcp/capMUI 的 v1 分支。
  - 六個既有前端(React 18、MUI 5)都收回 v1,以 submodule 引用,各專案用版本標籤鎖版。
  - repo 之後移到 bltwcp-cap 組織。
- **止血規則(擬)**:
  1. 不再新增副本:不得把 capMUI 複製進任何 repo;要用就以 submodule 引用 v1。
  2. 只加不改:不論在哪個專案或 v1 改 capMUI,只能新增選用的 props,不傳時行為不變;不改既有 props 的意義,不刪除、不改名。
  3. capMUI 的修改單獨成一筆 commit,只含 capMUI 的檔案。
  4. BA、CD 要改 capMUI,改在 capMUI repo 的 v1,不另開長期分支。
  5. apReport、AmazonSPA 的 capMUI 指標先不更新,收回 v1 時再處理。
  6. 指定一位 capMUI 負責人,各專案的 capMUI 修改都要經他看過。
- **定規則時的現況**(2026-11-06 fetch 後查 git 紀錄):
  - CA 從 2026-10-22 到 11-05 共 5 筆 commit 改到 capMUI,5 筆都和頁面程式放在同一筆 commit。
  - OP 從 2026-10-20 起沒有 commit 改到 capMUI;目前仍在分岔的只有 CA。
  - container_arrangement_ui(bltwcp-cap,Will 自 2026-04-20 起開發,共 14 筆)用 React 19、MUI 9,沒有引用 capMUI。poDetail 也沒有引用 capMUI。
- **待確認**:Will 說的「統一化」是統一到 capMUI v1,還是改用 container_arrangement_ui 那一套新版本。前者是本節的大方向;後者要另外評估六個前端升級 React、MUI 的成本。

<!-- 以下為附錄,貼到其他系統時可自此截斷 -->

## 附錄 A:對話原文與產生腳本

- `D:\Claude Cowork\CAP MUI Refactoring\對話原文\`
  - `A_CAP MUI analysis and refactor_20260523-0616.txt`、`B_CapMUI development guidelines_20260610.txt`、`C_了解文件關聯性_20260616.txt`:三段對話雙方的文字訊息,工具執行的輸出沒有收錄。檔內時間是 UTC,台灣時間為 UTC+8。對話 A 中段有兩則是載入 docx、xlsx 處理說明的系統文字,不是你寫的訊息。
  - `選項題問答.txt`:以選項題詢問的問題與你的回答。這部分存在工具結果裡,上面三個檔沒有收錄。
- `D:\Claude Cowork\CAP MUI Refactoring\產生腳本\`:對話 A 產生 Word 與 Excel 用的腳本,docx 用 Node.js、xlsx 用 Python。只做留存,沒有在新位置重跑過。
- 刪除 Project 前的原始紀錄位置:`C:\Users\user\AppData\Local\Claude-Data\claude_pzs8sxrjxfjjc\local-agent-mode-sessions\` 底下的 `local_f211ed64…`(對話 A)、`local_87c4ffe4…`(對話 B)、`local_95cbf2c8…`(對話 C)。

## 附錄 B:整理紀錄

- 2026-11-06:準備刪除 Project,整理三段對話成本檔;同日把 Project 資料夾的檔案從 C 槽搬到 `D:\Claude Cowork\CAP MUI Refactoring`。
- 2026-11-06:更正第 5 節 AmazonSPA 原寫「v0 線」,實為 master、v1、v2 共同主幹上的 2035e44;補上 2024 年 npm 套件 `cap-mui` 與公開 repo bltwcp/cap-mui。
- 2026-11-06:新增第 6 節,記錄 8/7「CA 專用」決定作廢、改走統一化,以及擬定的止血規則。
