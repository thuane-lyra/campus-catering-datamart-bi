-- =========================================================
-- Preenchimento da DimTempo
-- Intervalo: anos completos cobertos pelos dados (2023 a 2026)
-- =========================================================

DECLARE @DataInicio DATE = '2023-01-01';
DECLARE @DataFim    DATE = '2026-12-31';

WITH Datas AS (
    SELECT @DataInicio AS Data
    UNION ALL
    SELECT DATEADD(DAY, 1, Data) FROM Datas WHERE Data < @DataFim
)
INSERT INTO dbo.DimTempo
    (IdTempo, Data, Dia, Mes, NomeMes, Ano, Trimestre, Semestre, AnoLetivo, SemestreLetivo)
SELECT
    YEAR(d.Data) * 10000 + MONTH(d.Data) * 100 + DAY(d.Data),
    d.Data,
    DAY(d.Data),
    MONTH(d.Data),
    CASE MONTH(d.Data)
        WHEN 1  THEN 'janeiro'   WHEN 2  THEN 'fevereiro' WHEN 3  THEN 'março'
        WHEN 4  THEN 'abril'     WHEN 5  THEN 'maio'      WHEN 6  THEN 'junho'
        WHEN 7  THEN 'julho'     WHEN 8  THEN 'agosto'    WHEN 9  THEN 'setembro'
        WHEN 10 THEN 'outubro'   WHEN 11 THEN 'novembro'  WHEN 12 THEN 'dezembro'
    END,
    YEAR(d.Data),
    DATEPART(QUARTER, d.Data),
    CASE WHEN MONTH(d.Data) <= 6 THEN 1 ELSE 2 END,
    CASE WHEN MONTH(d.Data) >= 9
         THEN CONCAT(YEAR(d.Data), '/', RIGHT(CAST(YEAR(d.Data) + 1 AS CHAR(4)), 2))
         ELSE CONCAT(YEAR(d.Data) - 1, '/', RIGHT(CAST(YEAR(d.Data) AS CHAR(4)), 2))
    END,
    CASE WHEN MONTH(d.Data) IN (9, 10, 11, 12, 1) THEN 1
         WHEN MONTH(d.Data) BETWEEN 2 AND 7      THEN 2
         ELSE 0
    END
FROM Datas d
WHERE NOT EXISTS (SELECT 1 FROM dbo.DimTempo t WHERE t.Data = d.Data)
OPTION (MAXRECURSION 0);
GO

-- Verificação: deve dar 1461 linhas, de 2023-01-01 a 2026-12-31
SELECT COUNT(*) AS Linhas, MIN(Data) AS Primeira, MAX(Data) AS Ultima
FROM dbo.DimTempo;