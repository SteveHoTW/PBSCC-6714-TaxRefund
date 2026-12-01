# PBSCC-6714 Payment Mgmt - Tax Refund（退稅功能）

Steve 與 Will 交換工作包 E 的文件、提問與回覆用。程式不放這裡。

## 資料夾

| 資料夾 | 放什麼 | 誰更新 |
|---|---|---|
| `Requirements\` | 工作包、分工總表、參考文件。先讀 `Requirements\_說明.md` | Steve |
| `SQL Scripts\` | 查證與建置腳本、執行結果 | Steve |
| `Others\` | 提問、回覆、完成回報。一件事一個子資料夾，命名 `日期_主題` | Steve、Will |

## 怎麼用

- 開工或提問前先 `git pull`。
- `Requirements\` 與 `SQL Scripts\` 是快照，正本在 Steve 的電腦上。Will 要改這兩個資料夾的內容時，把要改的地方寫在 `Others\` 的提問裡，由 Steve 改正本後更新這裡。
- 提問寫成檔案放 `Others\<日期>_<主題>\`，回覆放同一個資料夾。
- push 之後對方不會自動收到通知，要另外說一聲。

## 不放進來的東西

- 密碼、連線字串、`appsettings*.json`、其他設定檔、部署包。
- `Requirements\會計參考檔\` 的 Excel 原始檔（`.xls`、`.xlsx`：大胖子表、出口退稅明細、稅局申報表，都是真實資料），由 Steve 另外提供。
