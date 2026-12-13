-- Opcional: criar e usar a base de dados
-- CREATE DATABASE DM_CampusAlimentar;
-- GO
-- USE DM_CampusAlimentar;
-- GO

-- ---------- Remover tabelas (ordem inversa das dependências) ----------
DROP TABLE IF EXISTS dbo.FatoServico;
DROP TABLE IF EXISTS dbo.DimUnidade;
DROP TABLE IF EXISTS dbo.DimTempo;
DROP TABLE IF EXISTS dbo.DimPeriodo;
DROP TABLE IF EXISTS dbo.DimOrigem;
GO

-- ---------- DimTempo ----------
CREATE TABLE dbo.DimTempo (
    IdTempo         INT          NOT NULL,
    Data            DATE         NOT NULL,
    Dia             TINYINT      NOT NULL,
    Mes             TINYINT      NOT NULL,
    NomeMes         VARCHAR(10)  NOT NULL,
    Ano             SMALLINT     NOT NULL,
    Trimestre       TINYINT      NOT NULL,
    Semestre        TINYINT      NOT NULL,
    AnoLetivo       CHAR(7)      NOT NULL,
    SemestreLetivo  TINYINT      NOT NULL,
    CONSTRAINT PK_DimTempo PRIMARY KEY (IdTempo),
    CONSTRAINT UQ_DimTempo_Data UNIQUE (Data),
    CONSTRAINT CK_DimTempo_Dia CHECK (Dia BETWEEN 1 AND 31),
    CONSTRAINT CK_DimTempo_Mes CHECK (Mes BETWEEN 1 AND 12),
    CONSTRAINT CK_DimTempo_Trimestre CHECK (Trimestre BETWEEN 1 AND 4),
    CONSTRAINT CK_DimTempo_Semestre CHECK (Semestre IN (1, 2)),
    CONSTRAINT CK_DimTempo_SemestreLetivo CHECK (SemestreLetivo IN (0, 1, 2))
);
GO

-- ---------- DimUnidade ----------
CREATE TABLE dbo.DimUnidade (
    IdUnidade        INT IDENTITY(1,1) NOT NULL,
    CodigoUnidade    CHAR(4)           NOT NULL,
    NomeUnidade      VARCHAR(120)      NOT NULL,
    TipoUnidade      VARCHAR(60)       NOT NULL,
    LugaresSentados  SMALLINT          NOT NULL,
    NomeCampus       VARCHAR(120)      NOT NULL,
    Concelho         VARCHAR(80)       NOT NULL,
    Distrito         VARCHAR(80)       NOT NULL,
    Latitude         DECIMAL(9,6)      NOT NULL,
    Longitude        DECIMAL(9,6)      NOT NULL,
    DataInicio       DATE              NOT NULL,
    DataFim          DATE              NOT NULL
                     CONSTRAINT DF_DimUnidade_DataFim DEFAULT ('9999-12-31'),
    IdUnidadeAtual   INT               NULL,  -- preenchido logo após o INSERT (ver nota)
    CONSTRAINT PK_DimUnidade PRIMARY KEY (IdUnidade),
    CONSTRAINT UQ_DimUnidade_Codigo_DataInicio UNIQUE (CodigoUnidade, DataInicio),
    CONSTRAINT FK_DimUnidade_UnidadeAtual
        FOREIGN KEY (IdUnidadeAtual) REFERENCES dbo.DimUnidade (IdUnidade),
    CONSTRAINT CK_DimUnidade_Lugares CHECK (LugaresSentados >= 0),
    CONSTRAINT CK_DimUnidade_Latitude CHECK (Latitude BETWEEN -90 AND 90),
    CONSTRAINT CK_DimUnidade_Longitude CHECK (Longitude BETWEEN -180 AND 180),
    CONSTRAINT CK_DimUnidade_Validade CHECK (DataFim >= DataInicio)
);
GO

-- ---------- DimPeriodo ----------
CREATE TABLE dbo.DimPeriodo (
    IdPeriodo      TINYINT IDENTITY(1,1) NOT NULL,
    CodigoPeriodo  CHAR(3)               NOT NULL,
    NomePeriodo    VARCHAR(20)           NOT NULL,
    HoraInicio     TIME(0)               NOT NULL,
    HoraFim        TIME(0)               NOT NULL,
    CONSTRAINT PK_DimPeriodo PRIMARY KEY (IdPeriodo),
    CONSTRAINT UQ_DimPeriodo_Codigo UNIQUE (CodigoPeriodo),
    CONSTRAINT CK_DimPeriodo_Horas CHECK (HoraFim > HoraInicio)
);
GO

-- ---------- DimOrigem ----------
CREATE TABLE dbo.DimOrigem (
    IdOrigem         TINYINT IDENTITY(1,1) NOT NULL,
    CodigoOrigem     VARCHAR(12)           NOT NULL,
    DescricaoOrigem  VARCHAR(60)           NOT NULL,
    CONSTRAINT PK_DimOrigem PRIMARY KEY (IdOrigem),
    CONSTRAINT UQ_DimOrigem_Codigo UNIQUE (CodigoOrigem)
);
GO

-- ---------- FatoServico ----------
CREATE TABLE dbo.FatoServico (
    IdFatoServico        BIGINT IDENTITY(1,1) NOT NULL,
    IdTempo              INT                  NOT NULL,
    IdUnidade            INT                  NOT NULL,
    IdPeriodo            TINYINT              NOT NULL,
    IdOrigem             TINYINT              NOT NULL,
    IdServicoOrigem      INT                  NOT NULL,
    RefeicoesPrevistas   INT                  NOT NULL,
    RefeicoesPreparadas  INT                  NOT NULL,
    RefeicoesServidas    INT                  NOT NULL,
    MassaPreparadaKg     DECIMAL(12,3)        NOT NULL,
    MassaServidaKg       DECIMAL(12,3)        NOT NULL,
    SobraAproveitadaKg   DECIMAL(12,3)        NOT NULL,
    DesperdicioKg        DECIMAL(12,3)        NOT NULL,
    ReceitaEur           DECIMAL(12,2)        NOT NULL,
    CustoDiretoEur       DECIMAL(12,2)        NOT NULL,
    CONSTRAINT PK_FatoServico PRIMARY KEY (IdFatoServico),
    CONSTRAINT FK_FatoServico_Tempo   FOREIGN KEY (IdTempo)   REFERENCES dbo.DimTempo (IdTempo),
    CONSTRAINT FK_FatoServico_Unidade FOREIGN KEY (IdUnidade) REFERENCES dbo.DimUnidade (IdUnidade),
    CONSTRAINT FK_FatoServico_Periodo FOREIGN KEY (IdPeriodo) REFERENCES dbo.DimPeriodo (IdPeriodo),
    CONSTRAINT FK_FatoServico_Origem  FOREIGN KEY (IdOrigem)  REFERENCES dbo.DimOrigem (IdOrigem),
    CONSTRAINT UQ_FatoServico_Origem_Servico UNIQUE (IdOrigem, IdServicoOrigem),
    CONSTRAINT UQ_FatoServico_Unidade_Tempo_Periodo UNIQUE (IdUnidade, IdTempo, IdPeriodo),
    CONSTRAINT CK_FatoServico_NaoNegativos CHECK (
        RefeicoesPrevistas  >= 0 AND RefeicoesPreparadas >= 0 AND RefeicoesServidas >= 0 AND
        MassaPreparadaKg    >= 0 AND MassaServidaKg      >= 0 AND
        SobraAproveitadaKg  >= 0 AND DesperdicioKg       >= 0 AND
        ReceitaEur          >= 0 AND CustoDiretoEur      >= 0
    ),
    CONSTRAINT CK_FatoServico_Servidas CHECK (RefeicoesServidas <= RefeicoesPreparadas),
    CONSTRAINT CK_FatoServico_BalancoMassa CHECK (
        ABS(MassaPreparadaKg - (MassaServidaKg + SobraAproveitadaKg + DesperdicioKg)) <= 0.010
    )
);
GO