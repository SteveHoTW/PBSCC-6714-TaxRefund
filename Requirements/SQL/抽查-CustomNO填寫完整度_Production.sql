-- ============================================================
-- 抽查:B_Customs_Declaration_Summary.CustomNO 填寫完整度(Phase 5 #20)
-- 環境:正式站 capbarbell(唯讀,只有 SELECT;Dev 版 2026-11-09 09:51 已跑,Dev 只有 24 筆有效預錄單、ETD 到 2025-04,看不出完整度)
-- 用法:SSMS 開啟後選 Results to Text(Ctrl+T)再執行,整段結果貼進同資料夾的 抽查-CustomNO填寫完整度_Production_結果.txt
-- 內容:1 資料新舊  2 CustomNO 填寫率(依 Status)  3 格式分布與樣本
--       4 同一報關單號掛多張預錄單  5 BOLNO 對回 PO_BOL
--       6 PO_BOL 端覆蓋率(依出口公司、年度)  7 Detail.ExportCompany 分布
--       8 202609 申報批次 106 張報關單號反查
-- 2026-11-09 Claude(BQL Payment Mgmt 退稅 session);正式站版多 2c
-- ============================================================
USE CAPBARBELL;
GO

SET NOCOUNT ON;

-- 防呆:這份是正式站版,在 Dev 跑會停(Dev 結果已有)
IF @@SERVERNAME LIKE '%DEV%'
BEGIN
    RAISERROR(N'這是正式站版,目前在 Dev(%s),停止。', 16, 1, @@SERVERNAME);
    RETURN;
END

PRINT N'== 0 環境 == ' + @@SERVERNAME + ' / ' + DB_NAME() + ' / ' + CONVERT(varchar(19), GETDATE(), 120);

-- 共用:整理後的 CustomNO(去空白)
IF OBJECT_ID('tempdb..#S') IS NOT NULL DROP TABLE #S;
SELECT  UID, ID AS PCDNo, Status, CAPNO, BOLNO, ETDDate, CreatedOn,
        CustomNO,
        REPLACE(REPLACE(REPLACE(ISNULL(CustomNO,''),' ',''),CHAR(9),''),CHAR(13),'') AS CustomNO_Clean
INTO    #S
FROM    B_Customs_Declaration_Summary;

PRINT '';
PRINT N'== 1 資料新舊:筆數、建立日期範圍、ETD 範圍(Status 0 Delete/100 Draft/200 Confirmed/300 ContractSend)==';
SELECT  Status,
        COUNT(*)            AS Rows_,
        MIN(CreatedOn)      AS CreatedOn_Min,
        MAX(CreatedOn)      AS CreatedOn_Max,
        MIN(ETDDate)        AS ETD_Min,
        MAX(ETDDate)        AS ETD_Max
FROM    #S
GROUP BY Status
ORDER BY Status;

PRINT '';
PRINT N'== 2 CustomNO 填寫率(依 Status)==';
SELECT  Status,
        COUNT(*)                                                        AS Rows_,
        SUM(CASE WHEN CustomNO_Clean = '' THEN 1 ELSE 0 END)            AS Empty_,
        SUM(CASE WHEN CustomNO_Clean <> '' THEN 1 ELSE 0 END)           AS Filled,
        SUM(CASE WHEN LEN(CustomNO_Clean) = 18
                  AND CustomNO_Clean NOT LIKE '%[^0-9]%' THEN 1 ELSE 0 END) AS Filled_18Digits,
        CAST(100.0 * SUM(CASE WHEN CustomNO_Clean <> '' THEN 1 ELSE 0 END) / COUNT(*) AS decimal(5,1)) AS FilledPct
FROM    #S
GROUP BY Status
ORDER BY Status;

PRINT '';
PRINT N'== 2b CustomNO 填寫率(非刪除,依 ETD 年度)==';
SELECT  YEAR(ETDDate) AS ETD_Year,
        COUNT(*) AS Rows_,
        SUM(CASE WHEN CustomNO_Clean <> '' THEN 1 ELSE 0 END) AS Filled,
        CAST(100.0 * SUM(CASE WHEN CustomNO_Clean <> '' THEN 1 ELSE 0 END) / COUNT(*) AS decimal(5,1)) AS FilledPct
FROM    #S
WHERE   Status <> 0
GROUP BY YEAR(ETDDate)
ORDER BY ETD_Year;

PRINT '';
PRINT N'== 2c CustomNO 是否還等於預錄單號 PCD#(非刪除;相等=報關後沒改成正式報關單號,或兩者本來就同號)==';
SELECT  YEAR(ETDDate) AS ETD_Year,
        COUNT(*) AS Rows_,
        SUM(CASE WHEN CustomNO_Clean = PCDNo THEN 1 ELSE 0 END)                 AS SameAsPCDNo,
        SUM(CASE WHEN CustomNO_Clean <> PCDNo THEN 1 ELSE 0 END)                AS DiffFromPCDNo,
        SUM(CASE WHEN LEFT(CustomNO_Clean,1) = 'E' THEN 1 ELSE 0 END)           AS StartsWithE,
        SUM(CASE WHEN LEFT(PCDNo,1) = 'E' AND CustomNO_Clean NOT LIKE 'E%' THEN 1 ELSE 0 END) AS E_PCD_ReplacedByDigits
FROM    #S
WHERE   Status <> 0
GROUP BY YEAR(ETDDate)
ORDER BY ETD_Year;

PRINT '';
PRINT N'== 3 格式分布:長度、是否全數字、前 4 碼(海關代碼)==';
SELECT  LEN(CustomNO_Clean)                                             AS Len_,
        CASE WHEN CustomNO_Clean LIKE '%[^0-9]%' THEN 'N' ELSE 'Y' END  AS AllDigits,
        LEFT(CustomNO_Clean, 4)                                         AS Prefix4,
        COUNT(*)                                                        AS Rows_
FROM    #S
WHERE   Status <> 0 AND CustomNO_Clean <> ''
GROUP BY LEN(CustomNO_Clean),
         CASE WHEN CustomNO_Clean LIKE '%[^0-9]%' THEN 'N' ELSE 'Y' END,
         LEFT(CustomNO_Clean, 4)
ORDER BY Rows_ DESC;

PRINT '';
PRINT N'== 3b 樣本 15 筆(最新 ETD,含原始值方便看空白/符號)==';
SELECT TOP 15 PCDNo, Status, CAPNO, BOLNO, '[' + ISNULL(CustomNO,'<NULL>') + ']' AS CustomNO_Raw, ETDDate
FROM    #S
WHERE   Status <> 0
ORDER BY ETDDate DESC, CreatedOn DESC;

PRINT '';
PRINT N'== 3c 不是 18 碼純數字的非空值(最多 50)==';
SELECT TOP 50 PCDNo, Status, BOLNO, '[' + CustomNO + ']' AS CustomNO_Raw, LEN(CustomNO_Clean) AS Len_, ETDDate
FROM    #S
WHERE   Status <> 0 AND CustomNO_Clean <> ''
  AND  (LEN(CustomNO_Clean) <> 18 OR CustomNO_Clean LIKE '%[^0-9]%')
ORDER BY ETDDate DESC;

PRINT '';
PRINT N'== 4 同一報關單號掛多張預錄單(非刪除)==';
SELECT  CustomNO_Clean, COUNT(*) AS Rows_, COUNT(DISTINCT BOLNO) AS DistinctBOL,
        MIN(PCDNo) AS PCDNo_Min, MAX(PCDNo) AS PCDNo_Max
FROM    #S
WHERE   Status <> 0 AND CustomNO_Clean <> ''
GROUP BY CustomNO_Clean
HAVING  COUNT(*) > 1
ORDER BY Rows_ DESC;

PRINT '';
PRINT N'== 5 BOLNO 對回 PO_BOL.BOL_NO(非刪除)==';
SELECT  COUNT(*)                                                         AS Rows_,
        SUM(CASE WHEN ISNULL(s.BOLNO,'') = '' THEN 1 ELSE 0 END)         AS BOLNO_Empty,
        SUM(CASE WHEN b.BOL_NO IS NOT NULL THEN 1 ELSE 0 END)            AS Matched_PO_BOL,
        SUM(CASE WHEN ISNULL(s.BOLNO,'') <> '' AND b.BOL_NO IS NULL THEN 1 ELSE 0 END) AS BOLNO_NotInPO_BOL
FROM    #S s
LEFT JOIN PO_BOL b ON b.BOL_NO = s.BOLNO
WHERE   s.Status <> 0;

PRINT '';
PRINT N'== 5b BOLNO 有值但 PO_BOL 找不到(最多 20)==';
SELECT TOP 20 s.PCDNo, s.Status, s.BOLNO, s.CustomNO, s.ETDDate
FROM    #S s
LEFT JOIN PO_BOL b ON b.BOL_NO = s.BOLNO
WHERE   s.Status <> 0 AND ISNULL(s.BOLNO,'') <> '' AND b.BOL_NO IS NULL
ORDER BY s.ETDDate DESC;

PRINT '';
PRINT N'== 6 PO_BOL 端覆蓋率:2025 起的 BOL,依出口公司 x 年度,幾張有預錄單、幾張預錄單填了 CustomNO ==';
SELECT  b.EXPORT_COMPANY,
        YEAR(b.ETD_DATE)                                                 AS ETD_Year,
        COUNT(*)                                                         AS BOL_Rows,
        SUM(CASE WHEN x.BOLNO IS NOT NULL THEN 1 ELSE 0 END)             AS HasPredeclaration,
        SUM(CASE WHEN x.HasCustomNO = 1 THEN 1 ELSE 0 END)               AS HasCustomNO,
        CAST(100.0 * SUM(CASE WHEN x.HasCustomNO = 1 THEN 1 ELSE 0 END) / COUNT(*) AS decimal(5,1)) AS CustomNOPct
FROM    PO_BOL b
OUTER APPLY (
    SELECT  s.BOLNO,
            MAX(CASE WHEN s.CustomNO_Clean <> '' THEN 1 ELSE 0 END) AS HasCustomNO
    FROM    #S s
    WHERE   s.Status <> 0 AND s.BOLNO = b.BOL_NO
    GROUP BY s.BOLNO
) x
WHERE   b.ETD_DATE >= '2025-01-01'
GROUP BY b.EXPORT_COMPANY, YEAR(b.ETD_DATE)
ORDER BY b.EXPORT_COMPANY, ETD_Year;

PRINT '';
PRINT N'== 7 Detail.ExportCompany 分布(非刪除預錄單,看 NBZH / TJZHJ 的實際寫法)==';
SELECT  d.ExportCompany, COUNT(DISTINCT d.SummaryUID) AS Summaries, COUNT(*) AS DetailRows
FROM    B_Customs_Declaration_Detail d
JOIN    #S s ON s.UID = d.SummaryUID
WHERE   s.Status <> 0
GROUP BY d.ExportCompany
ORDER BY Summaries DESC;

PRINT '';
PRINT N'== 8 202609 申報批次(NB 出口明细申报表)106 張報關單號反查 CustomNO ==';
IF OBJECT_ID('tempdb..#Decl') IS NOT NULL DROP TABLE #Decl;
CREATE TABLE #Decl (DeclNo varchar(18) NOT NULL PRIMARY KEY);
INSERT INTO #Decl (DeclNo) VALUES
    ('020220260000145013'),
    ('020220260000184934'),
    ('020220260000272560'),
    ('020220260000272660'),
    ('020220260000302083'),
    ('020220260000375310'),
    ('020220260000409669'),
    ('020220260000430521'),
    ('020220260000450067'),
    ('020220260000595025'),
    ('020220260000879610'),
    ('020220260000894045'),
    ('020220260000909332'),
    ('020220260000909333'),
    ('020220260000910320'),
    ('020220260000910383'),
    ('020220260000913870'),
    ('020220260000913976'),
    ('020220260000914467'),
    ('020220260000915773'),
    ('020220260000923199'),
    ('020220260000925534'),
    ('020220260000935675'),
    ('020220260000941106'),
    ('020220260000941455'),
    ('020220260000941456'),
    ('020220260000941457'),
    ('020220260000945854'),
    ('020220260000946999'),
    ('020220260000951571'),
    ('020220260000968969'),
    ('020220260000969749'),
    ('020220260000969753'),
    ('020220260000970258'),
    ('020220260000972659'),
    ('020220260000991158'),
    ('020220260000993954'),
    ('020220260000993957'),
    ('020220260000997101'),
    ('020220260000999040'),
    ('020220260001017943'),
    ('020220260001018060'),
    ('021720260000082898'),
    ('021720260000090251'),
    ('021720260000100103'),
    ('021720260000160791'),
    ('021720260000302579'),
    ('021720260000302713'),
    ('021720260000311097'),
    ('021720260000316250'),
    ('021720260000316727'),
    ('021720260000317167'),
    ('021720260000319324'),
    ('021720260000326730'),
    ('222920260003168507'),
    ('223120260001002339'),
    ('223120260002960930'),
    ('223120260003109558'),
    ('223120260003223098'),
    ('223120260003223106'),
    ('223120260003223313'),
    ('223120260003296599'),
    ('223120260003311768'),
    ('223120260003314284'),
    ('223120260003314573'),
    ('223120260003314574'),
    ('223120260003314576'),
    ('223120260003369409'),
    ('223120260003369419'),
    ('223120260003369446'),
    ('223120260003383413'),
    ('223120260003424683'),
    ('223120260003472508'),
    ('223120260003565043'),
    ('223120260003594324'),
    ('223120260003617400'),
    ('223120260003626485'),
    ('223120260003630487'),
    ('223120260003641931'),
    ('223120260003641937'),
    ('223120260003641978'),
    ('223120260003647948'),
    ('223120260003673343'),
    ('223120260003739797'),
    ('223120260003907660'),
    ('224920260000100529'),
    ('224920260000100530'),
    ('224920260000101207'),
    ('224920260000101208'),
    ('224920260000101211'),
    ('224920260000101797'),
    ('224920260000101820'),
    ('224920260000102682'),
    ('224920260000112648'),
    ('224920260000113369'),
    ('224920260000114058'),
    ('224920260000114071'),
    ('224920260000116065'),
    ('224920260000116774'),
    ('224920260000116777'),
    ('224920260000117509'),
    ('224920260000117510'),
    ('224920260000118230'),
    ('311720260679882626'),
    ('311720260679883439'),
    ('311720260679898781');

PRINT N'-- 8a 總覽:106 張裡幾張在 Dev 找得到(前 18 碼完全相同)、找到的有幾張 BOLNO 有值且在 PO_BOL';
SELECT  COUNT(*)                                                         AS DeclNos,
        SUM(CASE WHEN m.Hits > 0 THEN 1 ELSE 0 END)                      AS Found,
        SUM(CASE WHEN m.Hits > 1 THEN 1 ELSE 0 END)                      AS Found_MultiPCD,
        SUM(CASE WHEN m.Hits > 0 AND m.BOLMatched > 0 THEN 1 ELSE 0 END) AS Found_WithPO_BOL,
        SUM(CASE WHEN m.Hits = 0 THEN 1 ELSE 0 END)                      AS NotFound
FROM    #Decl d
CROSS APPLY (
    SELECT  COUNT(*) AS Hits,
            SUM(CASE WHEN b.BOL_NO IS NOT NULL THEN 1 ELSE 0 END) AS BOLMatched
    FROM    #S s
    LEFT JOIN PO_BOL b ON b.BOL_NO = s.BOLNO
    WHERE   s.Status <> 0 AND LEFT(s.CustomNO_Clean, 18) = d.DeclNo
) m;

PRINT N'-- 8b 找到的:報關單號 → 預錄單、BOL、Status、ETD';
SELECT  d.DeclNo, s.PCDNo, s.Status, s.BOLNO, s.CAPNO, s.ETDDate,
        CASE WHEN b.BOL_NO IS NULL THEN 'N' ELSE 'Y' END AS InPO_BOL
FROM    #Decl d
JOIN    #S s ON s.Status <> 0 AND LEFT(s.CustomNO_Clean, 18) = d.DeclNo
LEFT JOIN PO_BOL b ON b.BOL_NO = s.BOLNO
ORDER BY d.DeclNo, s.PCDNo;

PRINT N'-- 8c 找不到的報關單號(對照第 1 段的 ETD 範圍判讀)';
SELECT  d.DeclNo
FROM    #Decl d
WHERE   NOT EXISTS (SELECT 1 FROM #S s WHERE s.Status <> 0 AND LEFT(s.CustomNO_Clean, 18) = d.DeclNo)
ORDER BY d.DeclNo;

PRINT N'-- 8d 找不到的,再放寬用 LIKE 任意位置比對(抓前後多字元的填法)';
SELECT  d.DeclNo, s.PCDNo, s.Status, '[' + s.CustomNO + ']' AS CustomNO_Raw, s.BOLNO
FROM    #Decl d
JOIN    #S s ON s.Status <> 0 AND s.CustomNO_Clean LIKE '%' + d.DeclNo + '%'
WHERE   LEFT(s.CustomNO_Clean, 18) <> d.DeclNo
ORDER BY d.DeclNo;

DROP TABLE #Decl;
DROP TABLE #S;
PRINT '';
PRINT N'== 完成 ' + CONVERT(varchar(19), GETDATE(), 120) + ' ==';
