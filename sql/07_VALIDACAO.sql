USE DM_CampusAlimentar;
GO

/* ============================================================================
   1. INTEGRIDADE DO DATA MART (Contagens, Nulos e Negativos)
   ============================================================================ */
SELECT
    COUNT(*) AS [Total Registos FatoServico],
    SUM(CASE WHEN RefeicoesServidas < 0 OR DesperdicioKg < 0 OR CustoDiretoEur < 0 THEN 1 ELSE 0 END) AS [Qtd Negativos],
    SUM(CASE WHEN RefeicoesServidas > RefeicoesPreparadas THEN 1 ELSE 0 END) AS [Servidas > Preparadas],
    SUM(CASE WHEN ABS(MassaPreparadaKg - (MassaServidaKg + SobraAproveitadaKg + DesperdicioKg)) > 0.010 THEN 1 ELSE 0 END) AS [Erros Balanço Massa]
FROM FatoServico;
GO

/* ============================================================================
   2. PÁGINA 1 (VISÃO GERAL) — OS 9 CARTÕES DE KPI
   ============================================================================ */
SELECT
    COUNT(*)                                                                AS [Nº Serviços],
    SUM(RefeicoesServidas)                                                  AS [Refeições Servidas],
    CAST(SUM(MassaPreparadaKg) AS DECIMAL(18,3))                            AS [Massa Preparada (kg)],
    CAST(SUM(DesperdicioKg) AS DECIMAL(18,3))                               AS [Desperdício Alimentar (kg)],
    CAST(100.0 * SUM(DesperdicioKg) / NULLIF(SUM(MassaPreparadaKg), 0) AS DECIMAL(10,2))
                                                                            AS [Taxa de Desperdício (%)],
    CAST(100.0 * SUM(SobraAproveitadaKg) / NULLIF(SUM(MassaPreparadaKg), 0) AS DECIMAL(10,2))
                                                                            AS [Taxa de Aproveitamento de Sobras (%)],
    CAST(SUM(CustoDiretoEur) / NULLIF(SUM(RefeicoesServidas), 0) AS DECIMAL(10,2))
                                                                            AS [Custo Direto por Refeição (€)],
    CAST(SUM(ReceitaEur) AS DECIMAL(18,2))                                  AS [Receita de Refeições (€)],
    CAST(SUM(ReceitaEur) - SUM(CustoDiretoEur) AS DECIMAL(18,2))            AS [Saldo Receita - Custo Direto (€)],
    CAST(SUM(CustoDiretoEur) * (SUM(DesperdicioKg) / NULLIF(SUM(MassaPreparadaKg), 0)) AS DECIMAL(18,2))
                                                                            AS [Custo Estimado do Desperdício (€)],
    CAST((SUM(CustoDiretoEur) * (SUM(DesperdicioKg) / NULLIF(SUM(MassaPreparadaKg), 0)))
         / NULLIF(SUM(RefeicoesServidas), 0) AS DECIMAL(10,2))              AS [Custo do Desperdício por Refeição (€)]
FROM FatoServico;
GO

/* ============================================================================
   3. PÁGINA 1 (VISÃO GERAL) — EVOLUÇÃO MENSAL DA TAXA DE DESPERDÍCIO
   ============================================================================ */
SELECT
    t.Ano,
    t.NomeMes,
    CAST(SUM(f.DesperdicioKg) AS DECIMAL(18,3))                             AS [Desperdício (kg)],
    CAST(100.0 * SUM(f.DesperdicioKg) / NULLIF(SUM(f.MassaPreparadaKg), 0) AS DECIMAL(10,2))
                                                                            AS [Taxa de Desperdício (%)]
FROM FatoServico f
JOIN DimTempo t ON f.IdTempo = t.IdTempo
GROUP BY t.Ano, t.Mes, t.NomeMes
ORDER BY t.Ano, t.Mes;
GO

/* ============================================================================
   4. PÁGINA 2 (UNIDADES E PERÍODOS) — GRÁFICOS DE BARRAS POR UNIDADE
   ============================================================================ */
SELECT
    u.NomeUnidade                                                           AS [Unidade],
    COUNT(*)                                                                AS [Nº Serviços],
    CAST(SUM(f.DesperdicioKg) AS DECIMAL(18,3))                             AS [Desperdício Alimentar (kg)],
    CAST(100.0 * SUM(f.DesperdicioKg) / NULLIF(SUM(f.MassaPreparadaKg), 0) AS DECIMAL(10,2))
                                                                            AS [Taxa de Desperdício (%)],
    CAST(SUM(f.CustoDiretoEur) / NULLIF(SUM(f.RefeicoesServidas), 0) AS DECIMAL(10,2))
                                                                            AS [Custo Direto por Refeição (€)]
FROM FatoServico f
JOIN DimUnidade u ON f.IdUnidade = u.IdUnidade
GROUP BY u.NomeUnidade
ORDER BY [Taxa de Desperdício (%)] DESC;
GO

/* ============================================================================
   5. PÁGINA 2 (UNIDADES E PERÍODOS) — MATRIZ UNIDADE x PERÍODO (kg)
   ============================================================================ */
SELECT
    ISNULL(u.NomeUnidade, 'TOTAL')                                          AS [Unidade],
    CAST(SUM(CASE WHEN p.NomePeriodo = 'Almoço' THEN f.DesperdicioKg ELSE 0 END) AS DECIMAL(18,3)) AS [Almoço (kg)],
    CAST(SUM(CASE WHEN p.NomePeriodo = 'Jantar' THEN f.DesperdicioKg ELSE 0 END) AS DECIMAL(18,3)) AS [Jantar (kg)],
    CAST(SUM(f.DesperdicioKg) AS DECIMAL(18,3))                                                    AS [Total (kg)]
FROM FatoServico f
JOIN DimUnidade u ON f.IdUnidade = u.IdUnidade
JOIN DimPeriodo p ON f.IdPeriodo = p.IdPeriodo
GROUP BY ROLLUP(u.NomeUnidade)
ORDER BY CASE WHEN u.NomeUnidade IS NULL THEN 1 ELSE 0 END, u.NomeUnidade;
GO

/* ============================================================================
   6. PÁGINA 3 (INTEGRAÇÃO POR ORIGEM) — TABELA DE RECONCILIAÇÃO
   ============================================================================ */
SELECT
    ISNULL(o.CodigoOrigem, 'TOTAL')                                         AS [Origem],
    COUNT(*)                                                                AS [Nº Serviços],
    SUM(f.RefeicoesServidas)                                                AS [Refeições Servidas],
    CAST(SUM(f.MassaPreparadaKg) AS DECIMAL(18,3))                          AS [Massa Preparada (kg)],
    CAST(SUM(f.DesperdicioKg) AS DECIMAL(18,3))                             AS [Desperdício Alimentar (kg)],
    CAST(100.0 * SUM(f.DesperdicioKg) / NULLIF(SUM(f.MassaPreparadaKg), 0) AS DECIMAL(10,2))
                                                                            AS [Taxa de Desperdício (%)],
    CAST(SUM(f.CustoDiretoEur) / NULLIF(SUM(f.RefeicoesServidas), 0) AS DECIMAL(10,2))
                                                                            AS [Custo Direto por Refeição (€)],
    CAST(SUM(f.ReceitaEur) AS DECIMAL(18,2))                                AS [Receita de Refeições (€)],
    CAST(100.0 * SUM(f.SobraAproveitadaKg) / NULLIF(SUM(f.MassaPreparadaKg), 0) AS DECIMAL(10,2))
                                                                            AS [Taxa de Aproveitamento de Sobras (%)],
    CAST(SUM(f.ReceitaEur) - SUM(f.CustoDiretoEur) AS DECIMAL(18,2))        AS [Saldo Receita - Custo Direto (€)],
    CAST(SUM(f.CustoDiretoEur) * (SUM(f.DesperdicioKg) / NULLIF(SUM(f.MassaPreparadaKg), 0)) AS DECIMAL(18,2))
                                                                            AS [Custo Estimado do Desperdício (€)],
    CAST((SUM(f.CustoDiretoEur) * (SUM(f.DesperdicioKg) / NULLIF(SUM(f.MassaPreparadaKg), 0)))
         / NULLIF(SUM(f.RefeicoesServidas), 0) AS DECIMAL(10,2))            AS [Custo do Desperdício por Refeição (€)]
FROM FatoServico f
JOIN DimOrigem o ON f.IdOrigem = o.IdOrigem
GROUP BY ROLLUP(o.CodigoOrigem);
GO

/* ============================================================================
   7. VERIFICAÇÃO DE VERSÕES DA DIMUNIDADE (SCD / Alteração Controlada)
   ============================================================================ */
SELECT
    u.CodigoUnidade,
    u.NomeUnidade,
    u.LugaresSentados,
    u.DataInicio,
    u.DataFim,
    COUNT(f.IdUnidade) AS [Nº Serviços]
FROM DimUnidade u
LEFT JOIN FatoServico f ON u.IdUnidade = f.IdUnidade
GROUP BY u.CodigoUnidade, u.NomeUnidade, u.LugaresSentados, u.DataInicio, u.DataFim
ORDER BY u.CodigoUnidade, u.DataInicio;
GO