USE CAPBARBELL;
GO
/*
  PBSCC-6714 查證:轉艙列的原進倉工廠發票匯率,與逐列四捨五入的影響(由「查證_轉艙列取法_集合式查詢_正式站.sql」改寫)
  新增:步驟 3 多帶 Ref_Exchange_Rate、Ref_Currency、FOREIGN_CURRENCY;結果 1 多一欄逐列四捨五入的金額(工作包 E 的算法);
        結果 7 列原進倉發票的匯率分布;結果 8 全站工廠發票匯率不等於 1 的張數(依發票年)。
  原查證說明如下:
  查證:轉艙列資料的取法(待確認 CheckList 第 25 項)
  只讀,不改任何資料。
  目的:不用現有轉艙 SP(CAP_GET_WEN_DATA_BY_EXPORT_TAX_RETURN_TJDC_SP_BY_WMS,cursor 逐筆、每個 CAP# 約 5～11 秒),
        改用一次查完的集合式查詢,取出原進倉 CAP#、原進倉工廠、原進倉 PO Marks(Origin CAP PO#)與金額,並量時間。
  連結方式與 PBSC Cover Sheet(CAP_GET_COVER_SHEET_LN)、現有轉艙 SP 相同:
    出口 CAP# → PO_BOL → 倉庫廠商(VENDOR.BelongsToLoc 有值)的 PO_FACT_PO_HEADER → 出貨 PO
    → EORDER_HEADER.CUST_PON → SHIP_PACKAGING → SHIP_PACKAGING_INVENTORYPALLET.PO_NO = 原進倉 PO
    → 原進倉 PO 的 PO_FACT_PO_HEADER → 原進倉 BOL(EXPORT_REFERENCE = 原進倉 CAP#)→ 原進倉工廠發票單價(PO_INVOICE_DETAIL.UNIT_AMT)。
  金額 = 出貨數量(SHIP_PACKAGING.ShipQty)× 原進倉工廠發票單價(會議紀錄:入庫單價 × 出貨數量)。
  樣本:D:\Claude Cowork\BQL\Payment Mgmt\2026_DJCP EXPOR_NEW 20261104 1.xlsx 的 2026 年全部 40 列轉艙列(25 個出口 CAP#)。
  SSMS 請用 Results to Text(Ctrl+T)執行,結果貼到
  D:\Claude Cowork\BQL\Payment Mgmt\docs\SQL\PBSCC-6714_查證_轉艙匯率與四捨五入_正式站_結果.txt
  2026-11-24
*/
SET NOCOUNT ON;
PRINT N'== 0. 環境 ' + @@SERVERNAME + N' / ' + DB_NAME() + N' / ' + CONVERT(nvarchar(19), GETDATE(), 120);
DECLARE @t0 datetime2 = SYSDATETIME(), @t datetime2 = SYSDATETIME(), @n int;

IF OBJECT_ID('tempdb..#Excel') IS NOT NULL DROP TABLE #Excel;
IF OBJECT_ID('tempdb..#Cap') IS NOT NULL DROP TABLE #Cap;
IF OBJECT_ID('tempdb..#OutPO') IS NOT NULL DROP TABLE #OutPO;
IF OBJECT_ID('tempdb..#Link') IS NOT NULL DROP TABLE #Link;
IF OBJECT_ID('tempdb..#InPrice') IS NOT NULL DROP TABLE #InPrice;
IF OBJECT_ID('tempdb..#InPriceAgg') IS NOT NULL DROP TABLE #InPriceAgg;
IF OBJECT_ID('tempdb..#Res') IS NOT NULL DROP TABLE #Res;
CREATE TABLE #Excel (Tab varchar(10) COLLATE DATABASE_DEFAULT NOT NULL, CapNo varchar(30) COLLATE DATABASE_DEFAULT NOT NULL,
                     InCapExcel varchar(30) COLLATE DATABASE_DEFAULT NULL, InMarksExcel varchar(200) COLLATE DATABASE_DEFAULT NULL, ExcelY decimal(18,2) NULL);
INSERT INTO #Excel (Tab, CapNo, InCapExcel, InMarksExcel, ExcelY) VALUES
 ('JAN','HCH38-036','TJ37-050','HBDB-25-D2594TJ-TJW1',6750),
 ('JAN','HCH38-061','TJ37-032','FJZD-25-D5833TJ/D6208TJ/D6209TJ-TJW1',17470),
 ('JAN','HCH38-061','TJ37-038','FJZD-25-D8413TJ-TJW1',5350),
 ('JAN','HCH38-061','TJ37-066','HBXX-25-D8744TJ-TJW1',15420),
 ('JAN','GA38-045-1','TJ37-032','FJZD-25-D6203TJ/D6208TJ-TJW1',18920),
 ('JAN','GA38-045-1','TJ37-066','HBXX-25-D8744TJ-TJW1',17990),
 ('JAN','NJ38-055','TJ37-032','FJZD-25-D6208TJ/D6209TJ-TJW1',18920),
 ('JAN','NJ38-055','TJ37-066','HBXX-25-D8744TJ-TJW1',20560),
 ('FEB','CA38-058-2','TJ37-018','FJZD-24-D4796TJ-TJW1',3900),
 ('FEB','CA38-058-2','TJ37-032','FJZD-25-D6208TJ/D5833TJ/D6209TJ-TJW1',22820),
 ('FEB','CA38-058-2','TJ37-029','GDDL-24-D6097TJ-TJW1',4930),
 ('FEB','CA38-072-1','TJ37-032','FJZD-25-D6203TJ/D6209TJ/D5833TJ-TJW1',29200),
 ('FEB','HCH38-067','TJ37-032','FJZD-25-D6203TJ/D5833TJ/D6209TJ-TJW1',29200),
 ('FEB','HCH38-067','TJ37-038','FJZD-25-D8413TJ-TJW1',6160),
 ('FEB','IL38-058-2','TJ37-032','FJZD-25-D6209TJ/D6203TJ-TJW1',18920),
 ('FEB','IL38-063-1','TJ37-032','FJZD-25-D6208TJ/D5833TJ-TJW1',24592),
 ('FEB','IL38-063-1','TJ37-038','FJZD-25-D5832TJ-TJW1',4608),
 ('MAR','HCH38-089','TJ36-066',NULL,14600),
 ('MAR','HCH38-089','TJ37-028',NULL,755),
 ('MAR','HCH38-089','TJ37-032',NULL,47850),
 ('MAR','HCH38-089','TJ37-038',NULL,28742.07),
 ('MAR','ON38-034','TJ37-029','GDDZ-24-D6102TJ-TJW1',4470),
 ('MAR','ON38-034','TJ37-032','FJZD-25-D6208TJ-TJW1',3400),
 ('APR','ON38-038','TJ37-029','GDDZ-24-D6102TJ-TJW1',2980),
 ('APR','HCH38-114','TJ36-007','JSRJ-24-D3751TJ-TJW1',826.56),
 ('APR','HCH38-114','TJ36-004','JSSX-QD-23-D3683TJ/D3685TJ/D3686TJ/FTD3684TJ-TJW1',1921.68),
 ('APR','HCH38-114','STJ37-006','GDDL-25-FTD1580TJ-TJW1',1157.5),
 ('APR','HCH38-126-1','TJ38-001','FJZD-25-D4879TJ/D4885TJ/D4886TJ/D4887TJ-TJW1',87519.39),
 ('APR','HCH38-126-2','TJ38-001','FJZB-26-D4876TJ-TJW1',25550),
 ('APR','CA38-145-1','TJ38-001','FJZD-25-D4878TJ/D4883TJ/D4884TJ-TJW1',63550),
 ('APR','CA38-145-2','TJ38-001','FJZB-26-D4875TJ-TJW1',25550),
 ('APR','IL38-121-1','TJ38-001','FJZD-25-D4880TJ/D4888TJ-TJW1',54394),
 ('APR','IL38-121-2','TJ38-001','FJZB-26-D4877TJ-TJW1',25550),
 ('MAY','HCH38-142','TJ37-032','FJZD-25-D6208TJ-TJW1',5100),
 ('MAY','HCH38-142','TJ37-038','FJZD-25-D8413TJ-TJW1',12400),
 ('JUN','HCH38-177','TJ38-005','FJZD-26-D7012TJ-TJW1',56251.74),
 ('JUN','CA38-184','TJ38-005','FJZD-26-D7014TJ-TJW1',25050),
 ('JUN','IL38-176','TJ38-005','FJZD-26-D7011TJ-TJW1',25050),
 ('JUL','HCH38-211','TJ37-032','FJZD-25-D6208TJ-TJW1',15100),
 ('AUG','ON38-078-2','TJ37-060','HBDD-25-D5637TJ-TJW1',24700);
SELECT DISTINCT CapNo INTO #Cap FROM #Excel;

-- 步驟 1:出口 CAP# 的倉庫出貨 PO
SET @t = SYSDATETIME();
SELECT DISTINCT C.CapNo, BOL.BOL_NO, FPO.PO_NO AS OutPoNo, FPO.MARKS AS OutMarks, FPO.FACTORY_NO AS OutVendor
INTO #OutPO
FROM #Cap AS C
     INNER JOIN PO_BOL AS BOL ON BOL.EXPORT_REFERENCE = C.CapNo AND BOL.EBWF_STAGE NOT IN ('Canceled')
     INNER JOIN PO_FACT_PO_HEADER AS FPO ON FPO.BOL_NO = BOL.BOL_NO AND FPO.EBWF_STAGE NOT IN ('Canceled', 'Void')
     INNER JOIN VENDOR AS V ON V.VENDOR_NO = FPO.FACTORY_NO AND ISNULL(V.BelongsToLoc, '') <> '';
SET @n = @@ROWCOUNT;
PRINT N'步驟 1 出貨 PO:' + CAST(@n AS nvarchar(10)) + N' 筆,' + CAST(DATEDIFF(ms, @t, SYSDATETIME()) AS nvarchar(10)) + N' ms';

-- 步驟 2:出貨 PO → 出貨包裝 → 棧板上的原進倉 PO(同一包裝同一進倉 PO 只算一次)
SET @t = SYSDATETIME();
SELECT DISTINCT O.CapNo, O.OutPoNo, SP.[UID] AS PackUID, SP.ProdId, SP.ShipQty, SPIP.PO_NO AS InPoNo
INTO #Link
FROM #OutPO AS O
     INNER JOIN EORDER_HEADER AS EH ON EH.CUST_PON = O.OutPoNo
     INNER JOIN SHIP_PACKAGING AS SP ON SP.SYSPON = EH.PON
     INNER JOIN SHIP_PACKAGING_INVENTORYPALLET AS SPIP ON SPIP.BelongToUID = SP.[UID] AND ISNULL(SPIP.PO_NO, '') <> '';
SET @n = @@ROWCOUNT;
PRINT N'步驟 2 包裝 × 進倉 PO:' + CAST(@n AS nvarchar(10)) + N' 筆,' + CAST(DATEDIFF(ms, @t, SYSDATETIME()) AS nvarchar(10)) + N' ms';

-- 步驟 3:原進倉 PO 的 BOL、CAP#、工廠與工廠發票單價
SET @t = SYSDATETIME();
SELECT DISTINCT L.InPoNo, L.ProdId, PH.MARKS AS InMarks, FPO.FACTORY_NO AS InVendor, BOL.EXPORT_REFERENCE AS InCapNo,
       PIH.INV_NO AS InInvNo, PIH.[STATUS] AS InInvStatus, PID.UNIT_AMT,
       PIH.Ref_Exchange_Rate, PIH.Ref_Currency, PIH.FOREIGN_CURRENCY
INTO #InPrice
FROM (SELECT DISTINCT InPoNo, ProdId FROM #Link) AS L
     INNER JOIN PO_HEADER AS PH ON PH.PO_NO = L.InPoNo
     INNER JOIN PO_FACT_PO_HEADER AS FPO ON FPO.PO_NO = L.InPoNo AND FPO.EBWF_STAGE NOT IN ('Canceled', 'Void')
     INNER JOIN PO_BOL AS BOL ON BOL.BOL_NO = FPO.BOL_NO AND BOL.EBWF_STAGE NOT IN ('Canceled')
     INNER JOIN PO_INVOICE_HEADER AS PIH ON PIH.BOL_NO = BOL.BOL_NO AND PIH.[TYPE] = 'FACTORY' AND PIH.VENDOR_NO = FPO.FACTORY_NO AND PIH.PO_NO = FPO.FACT_PO_NO
     INNER JOIN PO_INVOICE_DETAIL AS PID ON PID.INV_NO = PIH.INV_NO AND PID.[DESCRIPTION] = L.ProdId;
SET @n = @@ROWCOUNT;
PRINT N'步驟 3 進倉單價:' + CAST(@n AS nvarchar(10)) + N' 筆,' + CAST(DATEDIFF(ms, @t, SYSDATETIME()) AS nvarchar(10)) + N' ms';

-- 步驟 4:依 出口 CAP# + 原進倉 CAP# + 原進倉工廠 加總
SET @t = SYSDATETIME();
SELECT InPoNo, ProdId, MIN(InMarks) AS InMarks, MIN(InVendor) AS InVendor, MIN(InCapNo) AS InCapNo,
       COUNT(DISTINCT InCapNo) AS InCapCnt, COUNT(DISTINCT UNIT_AMT) AS PriceCnt, MAX(UNIT_AMT) AS UnitAmt,
       COUNT(DISTINCT Ref_Exchange_Rate) AS RateCnt, MAX(Ref_Exchange_Rate) AS Rate
INTO #InPriceAgg
FROM #InPrice
GROUP BY InPoNo, ProdId;
SELECT L.CapNo, P.InCapNo, P.InVendor,
       CAST(SUM(L.ShipQty * P.UnitAmt) AS decimal(18,2)) AS SysAmt,
       SUM(ROUND(L.ShipQty * CAST(P.UnitAmt * P.Rate AS decimal(16,8)), 2)) AS RowRoundAmt,
       SUM(L.ShipQty) AS ShipQty
INTO #Res
FROM #Link AS L
     INNER JOIN #InPriceAgg AS P ON P.InPoNo = L.InPoNo AND P.ProdId = L.ProdId
GROUP BY L.CapNo, P.InCapNo, P.InVendor;
PRINT N'步驟 4 彙總:' + CAST(DATEDIFF(ms, @t, SYSDATETIME()) AS nvarchar(10)) + N' ms';
PRINT N'全部步驟合計:' + CAST(DATEDIFF(ms, @t0, SYSDATETIME()) AS nvarchar(10)) + N' ms(25 個出口 CAP#)';

PRINT N'== 1. 系統算出的轉艙列 對 Excel(Diff = 系統金額 − Excel Y)';
SELECT ISNULL(R.CapNo, X.CapNo) AS CapNo, ISNULL(R.InCapNo, X.InCapExcel) AS InCapNo, R.InVendor,
       STUFF((SELECT DISTINCT ',' + P2.InMarks
              FROM #Link AS L2 INNER JOIN #InPriceAgg AS P2 ON P2.InPoNo = L2.InPoNo AND P2.ProdId = L2.ProdId
              WHERE L2.CapNo = R.CapNo AND P2.InCapNo = R.InCapNo AND P2.InVendor = R.InVendor
              FOR XML PATH('')), 1, 1, '') AS SysInMarks,
       X.InMarksExcel, R.SysAmt, R.RowRoundAmt, R.RowRoundAmt - R.SysAmt AS RoundDiff, X.ExcelY, R.SysAmt - X.ExcelY AS Diff,
       CASE WHEN R.CapNo IS NULL THEN 'ExcelOnly' WHEN X.CapNo IS NULL THEN 'SysOnly' WHEN ABS(R.SysAmt - X.ExcelY) < 0.02 THEN 'Same' ELSE 'Diff' END AS Result
FROM #Res AS R
     FULL OUTER JOIN (SELECT CapNo, InCapExcel, SUM(ExcelY) AS ExcelY, MAX(InMarksExcel) AS InMarksExcel FROM #Excel GROUP BY CapNo, InCapExcel) AS X
       ON X.CapNo = R.CapNo AND X.InCapExcel = R.InCapNo
ORDER BY ISNULL(R.CapNo, X.CapNo), ISNULL(R.InCapNo, X.InCapExcel);

PRINT N'== 2. 診斷:同一個出貨包裝對到不只一張原進倉 PO(數量無法分到各 PO,會重複計算)';
SELECT CapNo, PackUID, ProdId, ShipQty, COUNT(*) AS InPoCnt FROM #Link GROUP BY CapNo, PackUID, ProdId, ShipQty HAVING COUNT(*) > 1 ORDER BY CapNo, ProdId;

PRINT N'== 3. 診斷:原進倉 PO + 品項 對到多個 CAP# 或多種單價';
SELECT InPoNo, ProdId, InMarks, InVendor, InCapNo, InCapCnt, PriceCnt, UnitAmt FROM #InPriceAgg WHERE InCapCnt > 1 OR PriceCnt > 1 ORDER BY InPoNo, ProdId;

PRINT N'== 4. 診斷:找到原進倉 PO 但找不到單價的出貨品項';
SELECT L.CapNo, L.InPoNo, L.ProdId, SUM(L.ShipQty) AS ShipQty
FROM #Link AS L LEFT JOIN #InPriceAgg AS P ON P.InPoNo = L.InPoNo AND P.ProdId = L.ProdId
WHERE P.InPoNo IS NULL GROUP BY L.CapNo, L.InPoNo, L.ProdId ORDER BY L.CapNo, L.InPoNo;

PRINT N'== 5. 診斷:原進倉工廠發票不是 Closed 的';
SELECT DISTINCT InCapNo, InVendor, InInvNo, InInvStatus FROM #InPrice WHERE ISNULL(InInvStatus, '') <> 'Closed' ORDER BY InCapNo;

PRINT N'== 6. 出口 CAP# 找不到倉庫出貨 PO 或找不到棧板連結的';
SELECT C.CapNo, (SELECT COUNT(*) FROM #OutPO AS O WHERE O.CapNo = C.CapNo) AS OutPoCnt, (SELECT COUNT(*) FROM #Link AS K WHERE K.CapNo = C.CapNo) AS LinkCnt
FROM #Cap AS C
WHERE NOT EXISTS (SELECT 1 FROM #Link AS K WHERE K.CapNo = C.CapNo)
ORDER BY C.CapNo;

PRINT N'== 7. 原進倉工廠發票的匯率與幣別分布(RateCnt > 1 表示同一進倉 PO + 品項有不同匯率)';
SELECT Ref_Exchange_Rate, Ref_Currency, FOREIGN_CURRENCY, COUNT(DISTINCT InInvNo) AS InvCnt FROM #InPrice GROUP BY Ref_Exchange_Rate, Ref_Currency, FOREIGN_CURRENCY ORDER BY 1, 2, 3;
SELECT InPoNo, ProdId, RateCnt, Rate FROM #InPriceAgg WHERE RateCnt > 1 ORDER BY InPoNo, ProdId;

PRINT N'== 8. 全站工廠發票匯率不等於 1 的張數(依發票年,不限出口公司與日期)';
SELECT YEAR(INVOICE_DATE) AS InvYear, Ref_Currency, ISNULL(FOREIGN_CURRENCY, N'(NULL)') AS FOREIGN_CURRENCY, COUNT(*) AS Cnt
FROM PO_INVOICE_HEADER WITH (NOLOCK)
WHERE [TYPE] = 'FACTORY' AND Ref_Exchange_Rate <> 1
GROUP BY YEAR(INVOICE_DATE), Ref_Currency, ISNULL(FOREIGN_CURRENCY, N'(NULL)')
ORDER BY 1, 2, 3;

PRINT N'== 完成 ' + CAST(DATEDIFF(ms, @t0, SYSDATETIME()) AS nvarchar(10)) + N' ms';
