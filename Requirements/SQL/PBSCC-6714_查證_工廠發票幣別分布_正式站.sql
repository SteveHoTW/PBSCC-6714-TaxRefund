/* PBSCC-6714 退稅：三家出口公司近兩年 BOL 底下的工廠發票，依幣別分組（唯讀）
   2026-11-24 16:00
   幣別判斷照工作包 E §2.4：Ref_Exchange_Rate 不等於 1 時取 Ref_Currency，等於 1 時取 ISNULL(FOREIGN_CURRENCY, 'USD')
   結果請貼到同資料夾的 PBSCC-6714_查證_工廠發票幣別分布_正式站_結果.txt */
USE CAPBARBELL;
GO

SELECT B.EXPORT_COMPANY,
       CASE WHEN H.Ref_Exchange_Rate <> 1 THEN H.Ref_Currency ELSE ISNULL(H.FOREIGN_CURRENCY, 'USD') END AS Currency_Rule,
       H.Ref_Currency,
       H.FOREIGN_CURRENCY,
       CASE WHEN H.Ref_Exchange_Rate = 1 THEN 1 ELSE 0 END AS RateIsOne,
       H.STATUS,
       COUNT(*)            AS Cnt,
       MIN(H.INVOICE_DATE) AS FirstInv,
       MAX(H.INVOICE_DATE) AS LastInv
FROM   PO_INVOICE_HEADER H WITH (NOLOCK)
       JOIN PO_BOL B WITH (NOLOCK) ON B.BOL_NO = H.BOL_NO
WHERE  H.TYPE = 'FACTORY'
  AND  B.EXPORT_COMPANY IN ('NBCP-E', 'TJZYJ-E', 'DJCP-E')
  AND  B.BILL_OF_LADING_DATE >= '2024-11-01'
GROUP BY B.EXPORT_COMPANY,
       CASE WHEN H.Ref_Exchange_Rate <> 1 THEN H.Ref_Currency ELSE ISNULL(H.FOREIGN_CURRENCY, 'USD') END,
       H.Ref_Currency,
       H.FOREIGN_CURRENCY,
       CASE WHEN H.Ref_Exchange_Rate = 1 THEN 1 ELSE 0 END,
       H.STATUS
ORDER BY B.EXPORT_COMPANY, Currency_Rule, H.STATUS;
GO
