-- =========================================================
-- Preenchimento das dimensões fixas: DimPeriodo e DimOrigem
-- =========================================================

-- ---------- DimPeriodo (valores de periodo_servico) ----------
INSERT INTO dbo.DimPeriodo (CodigoPeriodo, NomePeriodo, HoraInicio, HoraFim)
SELECT v.CodigoPeriodo, v.NomePeriodo, v.HoraInicio, v.HoraFim
FROM (VALUES
    ('ALM', 'Almoço', CAST('12:00' AS TIME(0)), CAST('14:30' AS TIME(0))),
    ('JAN', 'Jantar', CAST('19:00' AS TIME(0)), CAST('21:00' AS TIME(0)))
) AS v (CodigoPeriodo, NomePeriodo, HoraInicio, HoraFim)
WHERE NOT EXISTS (SELECT 1 FROM dbo.DimPeriodo p WHERE p.CodigoPeriodo = v.CodigoPeriodo);
GO

-- ---------- DimOrigem ----------
INSERT INTO dbo.DimOrigem (CodigoOrigem, DescricaoOrigem)
SELECT v.CodigoOrigem, v.DescricaoOrigem
FROM (VALUES
    ('MYSQL',     'Sistema central'),
    ('CSV_LOCAL', 'Registo local U016')
) AS v (CodigoOrigem, DescricaoOrigem)
WHERE NOT EXISTS (SELECT 1 FROM dbo.DimOrigem o WHERE o.CodigoOrigem = v.CodigoOrigem);
GO

-- Verificação
SELECT * FROM dbo.DimPeriodo;
SELECT * FROM dbo.DimOrigem;