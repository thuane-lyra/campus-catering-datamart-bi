-- Campus Alimentar | SI2 2026/2027 | Fontes 2.0 | Enunciado v9
-- MySQL 8.0.16 ou superior. Executar numa base NOVA, interrompendo ao primeiro erro.
-- Sem DROP e sem IF NOT EXISTS: evita misturar versões incompatíveis.
-- Chaves, tipos e domínios são impostos pelo motor. A elegibilidade analítica é validada no ETL.
SET NAMES utf8mb4;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';
CREATE DATABASE campus_alimentar_db CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE campus_alimentar_db;

CREATE TABLE localizacao (
  id_localizacao SMALLINT UNSIGNED NOT NULL COMMENT 'Identificador da localização.',
  codigo CHAR(3) NOT NULL COMMENT 'Código interno da localização.',
  municipio VARCHAR(80) NOT NULL COMMENT 'Nome do município.',
  distrito VARCHAR(80) NOT NULL COMMENT 'Nome do distrito.',
  pais_codigo CHAR(2) NOT NULL COMMENT 'Código do país.',
  latitude DECIMAL(9,6) NOT NULL COMMENT 'Latitude aproximada do município, em graus decimais.',
  longitude DECIMAL(9,6) NOT NULL COMMENT 'Longitude aproximada do município, em graus decimais.',
  PRIMARY KEY (id_localizacao),
  UNIQUE KEY uq_localizacao_codigo (codigo),
  CONSTRAINT ck_localizacao_id CHECK (id_localizacao > 0),
  CONSTRAINT ck_localizacao_lat CHECK (latitude BETWEEN -90 AND 90),
  CONSTRAINT ck_localizacao_lon CHECK (longitude BETWEEN -180 AND 180)
) ENGINE=InnoDB;

CREATE TABLE campus (
  id_campus SMALLINT UNSIGNED NOT NULL COMMENT 'Identificador do campus.',
  codigo CHAR(4) NOT NULL COMMENT 'Código interno do campus.',
  nome VARCHAR(120) NOT NULL COMMENT 'Designação fictícia do campus.',
  id_localizacao SMALLINT UNSIGNED NOT NULL COMMENT 'Localização do campus.',
  PRIMARY KEY (id_campus),
  UNIQUE KEY uq_campus_codigo (codigo),
  CONSTRAINT ck_campus_id CHECK (id_campus > 0),
  CONSTRAINT fk_campus_localizacao FOREIGN KEY (id_localizacao) REFERENCES localizacao (id_localizacao) ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE tipo_unidade (
  id_tipo_unidade TINYINT UNSIGNED NOT NULL COMMENT 'Identificador do tipo.',
  codigo VARCHAR(16) NOT NULL COMMENT 'Código interno do tipo.',
  designacao VARCHAR(60) NOT NULL COMMENT 'Designação legível do tipo.',
  descricao VARCHAR(240) NOT NULL COMMENT 'Descrição da operação habitual.',
  PRIMARY KEY (id_tipo_unidade),
  UNIQUE KEY uq_tipo_unidade_codigo (codigo),
  CONSTRAINT ck_tipo_unidade_id CHECK (id_tipo_unidade > 0)
) ENGINE=InnoDB;

CREATE TABLE unidade (
  id_unidade SMALLINT UNSIGNED NOT NULL COMMENT 'Identificador da unidade.',
  codigo CHAR(4) NOT NULL COMMENT 'Código interno da unidade.',
  nome VARCHAR(120) NOT NULL COMMENT 'Designação fictícia da unidade.',
  id_campus SMALLINT UNSIGNED NOT NULL COMMENT 'Campus ao qual pertence.',
  id_tipo_unidade TINYINT UNSIGNED NOT NULL COMMENT 'Tipo funcional da unidade.',
  lugares_sentados SMALLINT UNSIGNED NOT NULL COMMENT 'Lugares sentados disponíveis.',
  data_abertura DATE NOT NULL COMMENT 'Data de entrada em funcionamento.',
  origem_registo VARCHAR(12) NOT NULL COMMENT 'Origem operacional fixa da unidade nesta extração.',
  PRIMARY KEY (id_unidade),
  UNIQUE KEY uq_unidade_codigo (codigo),
  CONSTRAINT ck_unidade_id CHECK (id_unidade > 0),
  CONSTRAINT ck_unidade_lugares CHECK (lugares_sentados > 0),
  CONSTRAINT fk_unidade_campus FOREIGN KEY (id_campus) REFERENCES campus (id_campus) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_unidade_tipo FOREIGN KEY (id_tipo_unidade) REFERENCES tipo_unidade (id_tipo_unidade) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT ck_unidade_origem CHECK (origem_registo IN ('MYSQL', 'CSV_LOCAL'))
) ENGINE=InnoDB;

CREATE TABLE periodo_servico (
  id_periodo TINYINT UNSIGNED NOT NULL COMMENT 'Identificador do período.',
  codigo CHAR(3) NOT NULL COMMENT 'Código interno do período.',
  designacao VARCHAR(20) NOT NULL COMMENT 'Nome do período.',
  hora_inicio TIME NOT NULL COMMENT 'Hora habitual de início.',
  hora_fim TIME NOT NULL COMMENT 'Hora habitual de fim.',
  PRIMARY KEY (id_periodo),
  UNIQUE KEY uq_periodo_codigo (codigo),
  CONSTRAINT ck_periodo_id CHECK (id_periodo > 0),
  CONSTRAINT ck_periodo_horas CHECK (hora_fim > hora_inicio)
) ENGINE=InnoDB;

CREATE TABLE servico (
  id_servico INT UNSIGNED NOT NULL COMMENT 'Identificador operacional do serviço no sistema central MySQL.',
  id_unidade SMALLINT UNSIGNED NOT NULL COMMENT 'Unidade que realiza o serviço.',
  data_servico DATE NOT NULL COMMENT 'Data civil local do serviço.',
  id_periodo TINYINT UNSIGNED NOT NULL COMMENT 'Período do serviço.',
  estado VARCHAR(12) COLLATE utf8mb4_bin NOT NULL COMMENT 'Estado na extração congelada.',
  refeicoes_previstas INT UNSIGNED NOT NULL COMMENT 'Número de refeições estimado antes do serviço.',
  refeicoes_preparadas INT UNSIGNED NULL COMMENT 'Número de refeições confecionadas.',
  refeicoes_servidas INT UNSIGNED NULL COMMENT 'Número de refeições efetivamente entregues aos utentes.',
  massa_preparada_kg DECIMAL(12,3) NULL COMMENT 'Massa total de alimentos preparados, em kg.',
  massa_servida_kg DECIMAL(12,3) NULL COMMENT 'Massa entregue aos utentes, em kg.',
  sobra_aproveitada_kg DECIMAL(12,3) NULL COMMENT 'Alimentos preparados e não servidos encaminhados para aproveitamento/doação, em kg.',
  desperdicio_kg DECIMAL(12,3) NULL COMMENT 'Alimentos preparados e não servidos que foram descartados, em kg.',
  receita_eur DECIMAL(12,2) NULL COMMENT 'Receita da venda de refeições, em EUR.',
  custo_direto_eur DECIMAL(12,2) NULL COMMENT 'Custo dos géneros alimentares usados no serviço, em EUR.',
  criado_em DATETIME NOT NULL COMMENT 'Instante de criação do registo.',
  atualizado_em DATETIME NOT NULL COMMENT 'Instante da última atualização operacional.',
  observacoes VARCHAR(240) NULL COMMENT 'Nota livre sobre o serviço ou o seu apuramento.',
  PRIMARY KEY (id_servico),
  UNIQUE KEY uq_servico_unidade_data_periodo (id_unidade, data_servico, id_periodo),
  KEY ix_servico_data_estado (data_servico, estado),
  KEY ix_servico_periodo (id_periodo),
  CONSTRAINT ck_servico_id CHECK (id_servico > 0),
  CONSTRAINT ck_servico_estado CHECK (estado IN ('concluido', 'cancelado', 'planeado')),
  CONSTRAINT ck_servico_instantes CHECK (atualizado_em >= criado_em),
  CONSTRAINT fk_servico_unidade FOREIGN KEY (id_unidade) REFERENCES unidade (id_unidade) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_servico_periodo FOREIGN KEY (id_periodo) REFERENCES periodo_servico (id_periodo) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT ck_servico_massas_nao_negativas CHECK ((massa_preparada_kg IS NULL OR massa_preparada_kg >= 0) AND (massa_servida_kg IS NULL OR massa_servida_kg >= 0) AND (sobra_aproveitada_kg IS NULL OR sobra_aproveitada_kg >= 0) AND (desperdicio_kg IS NULL OR desperdicio_kg >= 0)),
  CONSTRAINT ck_servico_valores_nao_negativos CHECK ((receita_eur IS NULL OR receita_eur >= 0) AND (custo_direto_eur IS NULL OR custo_direto_eur >= 0))
) ENGINE=InnoDB;
