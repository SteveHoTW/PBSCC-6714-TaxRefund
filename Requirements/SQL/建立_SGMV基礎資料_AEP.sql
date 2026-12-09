/* ===============================================================================================
   建立 SGMV 當付款方(PayBy)的基礎資料 — AEP 庫
   專案:BQL Payment Mgmt(大胖子表系統化),PBSCB-XXXX 工作包 D T1 第 3 步
   產生日期:2026-11-09
   執行位置:DEV 的 AEP 庫。正式機執行前先問 Steve。
   可重跑:每段先 IF NOT EXISTS 再寫入;全部包在一個交易,出錯整批回復。

   建立內容:
   1. Core_Group:SGMV(Type、ParentUID、Status 照 HKKW 的群組;ID 與 Abbrev = SGMV;Name 用 PBSC VENDOR 的公司名)
   2. C_GroupMapping:MappingName = SGMV
      MappingID、SBTID、SBTName 填空字串:DEV 這三欄 NOT NULL,寫不進 NULL;
      Importer 以 string.IsNullOrEmpty(GroupMapping.MappingID) 判斷(AEPContext.cs 第 89 行),空字串與 NULL 行為相同,
      所以不會走「找不到 Party 時自動建立」那條路;HKKW 的 SBTID、SBTName 也是空字串。
   3. Core_Party × 3:NBCP-E、DJCP-E、TJZYJ-E(欄位對應照 AEPContext.GetParty 的建立寫法,第 59-75 行;
      值取自 DEV capbarbell.dbo.VENDOR,2026-11-09,寫成常值,正式站兩個庫是否同台未查,常值兩邊都能跑)
   4. Core_Party_Type_Relation × 3:每個 Party 掛 Core_Party_Type.ID = 'EXPORT'
   5. C_PaymentTerm:從 NBCP-E 群組複製 'B/L + 0'(Type = 1)到 SGMV 群組。
      出口公司沒有有效付款條件設定時,CAP_GET_INVOICE_EXPORT_HEADER 回 'B/L + 0'(該 SP 第 50-59 行);
      NBCP-E 群組找不到同 ID 的列時不自己編天數,只印警告。
      檢查腳本 B3-2 的 PaymentTermStr 若有非 NULL 的列(與匯入範圍重疊的有效期),那些付款條件 ID 也要複製(照第 5 段再加一段),否則該段期間的發票會找不到付款條件。

   不建:科目、科目對照、銀行帳戶(工作包 D T7,等會計回覆);XMZT-E 的 Party(該案已暫停)。

   執行後要重載 DEV AP 站台快取:cacheReload.ashx?k=Group、?k=Vendor、?k=PaymentTerm,或重啟站台。
   =============================================================================================== */
SET NOCOUNT ON;
SET XACT_ABORT ON;
USE [AEP];

BEGIN TRANSACTION;

DECLARE @User NVARCHAR(50) = N'PBSCB-XXXX D';
DECLARE @Now  DATETIME     = GETDATE();

------------------------------------------------------------------------------------------------
-- 0. 前置檢查:HKKW 群組(取 Type / ParentUID / Status 的範本)、EXPORT 型別
------------------------------------------------------------------------------------------------
DECLARE @RefType INT, @RefParentUID UNIQUEIDENTIFIER, @RefStatus INT;
SELECT TOP 1 @RefType = G.Type, @RefParentUID = G.ParentUID, @RefStatus = G.Status
FROM   C_GroupMapping M INNER JOIN Core_Group G ON G.UID = M.GroupUID
WHERE  M.MappingName = N'HKKW';
IF @RefType IS NULL THROW 50001, N'找不到 HKKW 群組(C_GroupMapping.MappingName = HKKW),無法取範本,停止。', 1;

DECLARE @ExportTypeUID UNIQUEIDENTIFIER;
SELECT @ExportTypeUID = T.UID FROM Core_Party_Type T WHERE T.ID = N'EXPORT';
IF @ExportTypeUID IS NULL THROW 50002, N'Core_Party_Type 沒有 ID = EXPORT,不自己新增 Party 型別,回報 Steve。', 1;

------------------------------------------------------------------------------------------------
-- 1. Core_Group:SGMV
------------------------------------------------------------------------------------------------
DECLARE @GroupUID UNIQUEIDENTIFIER, @ExistType INT, @ExistStatus INT;

SELECT TOP 1 @GroupUID = G.UID, @ExistType = G.Type, @ExistStatus = G.Status
FROM   C_GroupMapping M INNER JOIN Core_Group G ON G.UID = M.GroupUID
WHERE  M.MappingName = N'SGMV' OR M.MappingID = N'SGMV';

IF @GroupUID IS NULL
    SELECT TOP 1 @GroupUID = G.UID, @ExistType = G.Type, @ExistStatus = G.Status
    FROM   Core_Group G WHERE G.ID = N'SGMV';

-- 既有群組的 Type 不是 300 或 Status 不是 1:改既有列可能影響已在用的地方,停止回報
IF @GroupUID IS NOT NULL AND (@ExistType <> 300 OR @ExistStatus <> 1)
    THROW 50003, N'既有 SGMV 群組的 Type 不是 300 或 Status 不是 1,不自行修改,回報 Steve。', 1;

IF @GroupUID IS NULL
BEGIN
    SET @GroupUID = NEWID();
    INSERT INTO Core_Group (UID, ID, ParentUID, Name, Description, Abbrev, Type, Status, Sort, CreatedBy, CreatedOn, ModifiedBy, ModifiedOn)
    VALUES (@GroupUID, N'SGMV', @RefParentUID, N'MAVIET SUPPLIES PTE. LTD', NULL, N'SGMV', @RefType, @RefStatus,
            (SELECT ISNULL(MAX(Sort), 0) + 1 FROM Core_Group WHERE Type = @RefType),
            @User, @Now, @User, @Now);
END

------------------------------------------------------------------------------------------------
-- 2. C_GroupMapping:MappingName = SGMV
------------------------------------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM C_GroupMapping WHERE GroupUID = @GroupUID AND MappingName = N'SGMV')
    INSERT INTO C_GroupMapping (UID, GroupUID, SBTID, SBTName, MappingID, MappingName)
    VALUES (NEWID(), @GroupUID, '', N'', N'', N'SGMV');

------------------------------------------------------------------------------------------------
-- 3. Core_Party × 3(出口公司在 SGMV 群組底下的收款方)
--    欄位:Name ← VENDOR_COMPANY_NAME;Country / State / City / Zip / Address / Phone / Fax ← 同名 VENDOR 欄位;Status = 1
------------------------------------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM Core_Party WHERE GroupUID = @GroupUID AND ID = N'NBCP-E')
    INSERT INTO Core_Party (UID, GroupUID, ID, Name, Status, Country, State, City, Zip, Address, Phone, Fax, CreatedBy, CreatedOn, ModifiedBy, ModifiedOn)
    VALUES (NEWID(), @GroupUID, N'NBCP-E', N'宁波镇华健身器材有限公司', 1, N'CHINA', N'ZHEJIANG', N'宁波', N'315800-5566',
            N'5566 RM. 2104 Pacific International Building, 500 Mingzhou Road, Beilun District',
            '0086-574- 81618398', '0086-574-86869116', @User, @Now, @User, @Now);

IF NOT EXISTS (SELECT 1 FROM Core_Party WHERE GroupUID = @GroupUID AND ID = N'DJCP-E')
    INSERT INTO Core_Party (UID, GroupUID, ID, Name, Status, Country, State, City, Zip, Address, Phone, Fax, CreatedBy, CreatedOn, ModifiedBy, ModifiedOn)
    VALUES (NEWID(), @GroupUID, N'DJCP-E', N'天津镇华金国际贸易有限公司', 1, N'CHINA', N'', N'天津', N'',
            N'Tianjin free trade zone(dongjiang bonded port) lanzhou road no.565(haize logistics park 6-4-203)',
            '0086-22-59820925    ', '0086-22-59820926', @User, @Now, @User, @Now);

IF NOT EXISTS (SELECT 1 FROM Core_Party WHERE GroupUID = @GroupUID AND ID = N'TJZYJ-E')
    INSERT INTO Core_Party (UID, GroupUID, ID, Name, Status, Country, State, City, Zip, Address, Phone, Fax, CreatedBy, CreatedOn, ModifiedBy, ModifiedOn)
    VALUES (NEWID(), @GroupUID, N'TJZYJ-E', N'镇宇金（天津）实业有限公司', 1, N'CHINA', N'天津', N'天津', N'00000',
            N'镇宇金（天津）实业有限公司', '', '', @User, @Now, @User, @Now);

------------------------------------------------------------------------------------------------
-- 4. Core_Party_Type_Relation × 3:掛 EXPORT 型別(Vendor 下拉靠 Party 型別才撈得到)
------------------------------------------------------------------------------------------------
INSERT INTO Core_Party_Type_Relation (PartyUID, TypeUID, Status, CreatedBy, CreatedOn, ModifiedBy, ModifiedOn)
SELECT P.UID, @ExportTypeUID, 1, @User, @Now, @User, @Now
FROM   Core_Party P
WHERE  P.GroupUID = @GroupUID
  AND  P.ID IN (N'NBCP-E', N'DJCP-E', N'TJZYJ-E')
  AND  NOT EXISTS (SELECT 1 FROM Core_Party_Type_Relation R WHERE R.PartyUID = P.UID AND R.TypeUID = @ExportTypeUID);

------------------------------------------------------------------------------------------------
-- 5. C_PaymentTerm:從 NBCP-E 群組複製 'B/L + 0'(Type = 1)
------------------------------------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM C_PaymentTerm WHERE GroupUID = @GroupUID AND Type = 1 AND ID = 'B/L + 0')
BEGIN
    IF EXISTS (SELECT 1 FROM C_PaymentTerm PT INNER JOIN C_GroupMapping M ON M.GroupUID = PT.GroupUID
               WHERE M.MappingName = N'NBCP-E' AND PT.Type = 1 AND PT.Status = 1 AND PT.ID = 'B/L + 0')
        INSERT INTO C_PaymentTerm (UID, Type, GroupUID, ID, Name, Description, DiscountRate, DiscountDays, DueDays, Status, CreatedBy, CreatedOn, ModifiedBy, ModifiedOn)
        SELECT TOP 1 NEWID(), PT.Type, @GroupUID, PT.ID, PT.Name, PT.Description, PT.DiscountRate, PT.DiscountDays, PT.DueDays, PT.Status, @User, @Now, @User, @Now
        FROM   C_PaymentTerm PT INNER JOIN C_GroupMapping M ON M.GroupUID = PT.GroupUID
        WHERE  M.MappingName = N'NBCP-E' AND PT.Type = 1 AND PT.Status = 1 AND PT.ID = 'B/L + 0';
    ELSE
        PRINT N'警告:NBCP-E 群組找不到 Type = 1、Status = 1 的 B/L + 0,沒有複製付款條件(不自己編天數,回報 Steve);匯入仍可執行,到期日會等於 Invoice Date。';
END

------------------------------------------------------------------------------------------------
-- 6. 結果(本次交易內)
------------------------------------------------------------------------------------------------
SELECT N'Core_Group' AS Tbl, G.UID, G.ID, G.Name, G.Abbrev, G.Type, G.Status, G.ParentUID, G.Sort FROM Core_Group G WHERE G.UID = @GroupUID;
SELECT N'C_GroupMapping' AS Tbl, M.MappingName, M.MappingID, M.SBTID, M.SBTName, M.GroupUID FROM C_GroupMapping M WHERE M.GroupUID = @GroupUID;
SELECT N'Core_Party' AS Tbl, P.ID, P.Name, P.Status, T.ID AS PartyType
FROM   Core_Party P
       LEFT JOIN Core_Party_Type_Relation R ON R.PartyUID = P.UID
       LEFT JOIN Core_Party_Type T ON T.UID = R.TypeUID
WHERE  P.GroupUID = @GroupUID
ORDER BY P.ID;
SELECT N'C_PaymentTerm' AS Tbl, PT.ID, PT.Name, PT.DueDays, PT.DiscountDays, PT.DiscountRate, PT.Type, PT.Status FROM C_PaymentTerm PT WHERE PT.GroupUID = @GroupUID;

COMMIT TRANSACTION;
