#!/usr/bin/env python3
import os
import sys
import mysql.connector as mysql
import pyodbc
import csv
from decimal import Decimal, InvalidOperation
from datetime import datetime, date

# Variaveis de ligação aos SGBD
# MySQL
MYSQL_HOST = os.getenv("MYSQL_HOST", "127.0.0.1") # ip da maquina onde está o mysql (localhost)
MYSQL_PORT = int(os.getenv("MYSQL_PORT", "3306")) #porta do mysql (só mudar se alterou na instalação)
MYSQL_USER = os.getenv("MYSQL_USER", "root") # introduzir user
MYSQL_PWD  = os.getenv("MYSQL_PWD",  "1234") # introduzir password
MYSQL_DB   = os.getenv("MYSQL_DB",   "campus_alimentar_db") # introduzir nome da bd operacional

# SQL Server
MSSQL_HOST   = os.getenv("MSSQL_HOST", "127.0.0.1") # ip da maquina onde está o mysql (localhost)
MSSQL_PORT   = int(os.getenv("MSSQL_PORT", "1433")) #porta do mssql (só mudar se alterou na instalação)
MSSQL_USER   = os.getenv("MSSQL_USER", "sa") # introduzir user
MSSQL_PWD    = os.getenv("MSSQL_PWD",  "1234")  # introduzir password
MSSQL_DB     = os.getenv("MSSQL_DB",   "DM_CampusAlimentar") # introduzir nome da bd dw
MSSQL_DRIVER = os.getenv("MSSQL_DRIVER", "ODBC Driver 18 for SQL Server")  # o driver que foi instalado

CSV_PATH = os.getenv("CSV_PATH", "servicos_cantina_local.csv") # caminho do ficheiro CSV da U016
DATA_ALTERACAO = os.getenv("DATA_ALTERACAO", "")  # AAAA-MM-DD; vazio = data de hoje (início das novas versões de unidade)
DATA_MIN = date(2023, 1, 1)     # intervalo da DimTempo (04_POPULATE_DIMTEMPO.sql)
DATA_MAX = date(2026, 12, 31)

MAP_PERIODO = {"ALMOCO": "ALM", "JANTAR": "JAN"}                  # harmonização dos períodos
MAP_ESTADO  = {"F": "concluido", "C": "cancelado", "P": "planeado"}  # harmonização dos estados

TOLERANCIA_KG = Decimal("0.010")     # tolerância do balanço de massas (10 g)
PERIODOS_VALIDOS = {"ALM", "JAN"}
NOMES_MEDIDAS = ["refeicoes_previstas", "refeicoes_preparadas", "refeicoes_servidas",
                 "massa_preparada_kg", "massa_servida_kg", "sobra_aproveitada_kg",
                 "desperdicio_kg", "receita_eur", "custo_direto_eur"]   # mesma ordem do tuplo (posições 5 a 13)

#funções auxiliares de conversão

def to_int(texto):
    """'' -> None (ausente); '206' -> 206; valor inválido (ex.: '161,5') fica como texto."""
    if texto == "":
        return None
    try:
        return int(texto)
    except ValueError:
        return texto

def to_decimal(texto):
    """'840,14' -> Decimal('840.14'); '' -> None; valor inválido (ex.: 'ND') fica como texto."""
    if texto == "":
        return None
    try:
        return Decimal(texto.replace(",", "."))
    except InvalidOperation:
        return texto

def g_to_kg(texto):
    """gramas -> kg, sem arredondar: '250750' -> Decimal('250.75')."""
    valor = to_decimal(texto)
    return valor / Decimal(1000) if isinstance(valor, Decimal) else valor

def to_date(texto):
    """'17/03/2026' -> date(2026, 3, 17); data impossível (ex.: 31/02/2025) fica como texto."""
    try:
        return datetime.strptime(texto, "%d/%m/%Y").date()
    except ValueError:
        return texto

def validar_servico(s, origens, aberturas) :
    """Devolve None se o serviço é válido, ou o motivo (texto) da primeira regra violada."""
    origem, id_, unidade, data, periodo = s[0], s[1], s[2], s[3], s[4]
    medidas = s[5:14]

    if not isinstance(id_, int) or id_ <= 0:
        return f"id de serviço inválido: '{id_}'"
    # unidade existe no cadastro e pertence à origem prevista
    if unidade not in origens:
        return f"unidade desconhecida: {unidade}"
    if origens[unidade] != origem:
        return f"unidade {unidade} pertence à origem {origens[unidade]}, não a {origem}"
    if periodo not in PERIODOS_VALIDOS:
        return f"período desconhecido: {periodo}"
    if isinstance(data, str):                       # ficou como texto = data impossível
        return f"data inválida: '{data}'"
    if not (DATA_MIN <= data <= DATA_MAX):          # fora do calendário da DimTempo
        return f"data {data} fora do calendário do data mart ({DATA_MIN} a {DATA_MAX})"
    if data < aberturas[unidade]:                   # serviço anterior à abertura da unidade
        return f"data {data} anterior à abertura da unidade {unidade} ({aberturas[unidade]})"   
    # as 9 medidas preenchidas (None = em falta) e com formato válido (str = formato inválido)
    for nome, v in zip(NOMES_MEDIDAS, medidas):
        if v is None:
            return f"{nome} em falta"
        if isinstance(v, str):
            return f"{nome} com formato inválido: '{v}'"
    # sem negativos (0 é válido!)
    for nome, v in zip(NOMES_MEDIDAS, medidas):
        if v < 0:
            return f"{nome} negativo: {v}"
    # servidas não podem exceder as preparadas
    if s[7] > s[6]:
        return f"refeições servidas ({s[7]}) > preparadas ({s[6]})"
    # balanço: preparada = servida + sobra + desperdício (até 0,010 kg)
    dif = abs(s[8] - (s[9] + s[10] + s[11]))
    if dif > TOLERANCIA_KG:
        return f"balanço de massas fora da tolerância: diferença de {dif} kg"
    return None 

def remover_duplicados(servicos):
    """Recebe os serviços já validados. Devolve (únicos, quarentena, nº de idênticos eliminados)."""
    # 1.ª regra de identidade: (origem, id do serviço nessa origem)
    grupos = {}
    for s in servicos:
        grupos.setdefault((s[0], s[1]), []).append(s)     # agrupa as versões do mesmo serviço

    unicos, quarentena, identicos = [], [], 0
    for (origem, id_), versoes in grupos.items():
        if len(versoes) == 1:                              # só uma versão: ok
            unicos.append(versoes[0])
        elif all(v == versoes[0] for v in versoes):        # várias versões, todas iguais: fica uma
            unicos.append(versoes[0])
            identicos += len(versoes) - 1
        else:                                              # versões diferentes: nenhuma é carregada
            for _ in versoes:
                quarentena.append((origem, id_, "versões contraditórias do mesmo serviço (mesmo id, valores diferentes)"))

    # 2.ª regra de identidade: (unidade, data, período) não pode repetir
    por_chave = {}
    for s in unicos:
        por_chave.setdefault((s[2], s[3], s[4]), []).append(s)
    finais = []
    for chave, lista in por_chave.items():
        if len(lista) == 1:
            finais.append(lista[0])
        else:                                              # registos diferentes para o mesmo serviço
            for v in lista:
                quarentena.append((v[0], v[1], f"mesma unidade/data/período que outro serviço: {chave}"))
    return finais, quarentena, identicos

# ligação ao SGBD mysql

def get_mysql_conn():
    """Liga ao MySQL via mysql-connector-python."""
    return mysql.connect(
        host=MYSQL_HOST, port=MYSQL_PORT,
        user=MYSQL_USER, password=MYSQL_PWD,
        database=MYSQL_DB, autocommit=True, charset="utf8mb4"
    )

# ligação ao SGBD MSSQL
def get_mssql_conn():
    """Liga ao SQL Server via pyodbc (schema padrão: dbo)."""
    conn_str = (
        f"DRIVER={{{MSSQL_DRIVER}}};SERVER={MSSQL_HOST},{MSSQL_PORT};"
        f"DATABASE={MSSQL_DB};UID={MSSQL_USER};PWD={MSSQL_PWD};"
        f"TrustServerCertificate=Yes;"
    )
    return pyodbc.connect(conn_str)

# Se chegou até aqui sem erros, já tem a ligação ponta a ponta efetuada mysql-mssql

# 1 - Retirar os dados da base de dados operacional mysql
def fetch_from_mysql(conn):

    try: # Entra num bloco try para garantir que fechamos a ligação, mesmo que haja erro.
        cur = conn.cursor(dictionary=True) # cria um cursor que devolve cada linha como dicionário ({"coluna": valor})
        
        cur.execute("""
            SELECT u.codigo AS codigo_unidade, u.nome AS nome_unidade,
                t.designacao AS tipo_unidade, u.lugares_sentados,
                c.nome AS nome_campus, l.municipio AS concelho,
                l.distrito, l.latitude, l.longitude, u.data_abertura
            FROM unidade u
            JOIN campus c       ON c.id_campus = u.id_campus
            JOIN tipo_unidade t ON t.id_tipo_unidade = u.id_tipo_unidade
            JOIN localizacao l  ON l.id_localizacao = c.id_localizacao
        """)

        unidades = [(
            r["codigo_unidade"], r["nome_unidade"], r["tipo_unidade"], r["lugares_sentados"],
            r["nome_campus"], r["concelho"], r["distrito"], r["latitude"], r["longitude"],
            r["data_abertura"]
        ) for r in cur.fetchall()]
        
        cur.execute("""
            SELECT s.id_servico, u.codigo AS codigo_unidade, p.codigo AS codigo_periodo,
                s.data_servico, s.estado,
                s.refeicoes_previstas, s.refeicoes_preparadas, s.refeicoes_servidas,
                s.massa_preparada_kg, s.massa_servida_kg, s.sobra_aproveitada_kg,
                s.desperdicio_kg, s.receita_eur, s.custo_direto_eur
            FROM servico s
            JOIN unidade u         ON u.id_unidade = s.id_unidade
            JOIN periodo_servico p ON p.id_periodo = s.id_periodo
        """)
        raw = cur.fetchall()

        servicos = []
        excluidos = 0
        for r in raw:
            if r["estado"] != "concluido":   # regra do enunciado: só concluídos
                excluidos += 1
                continue
            servicos.append((
                "MYSQL", r["id_servico"], r["codigo_unidade"], r["data_servico"], r["codigo_periodo"],
                r["refeicoes_previstas"], r["refeicoes_preparadas"], r["refeicoes_servidas"],
                r["massa_preparada_kg"], r["massa_servida_kg"], r["sobra_aproveitada_kg"],
                r["desperdicio_kg"], r["receita_eur"], r["custo_direto_eur"]
            ))
        print(f" Serviços excluídos (não concluídos): {excluidos}")
        cur.execute("SELECT codigo, origem_registo FROM unidade")
        origens = {r["codigo"]: r["origem_registo"] for r in cur.fetchall()}   # {"U001": "MYSQL", ..., "U016": "CSV_LOCAL"}
        return unidades, servicos, origens
    finally:
        conn.close()

#CSV
def fetch_from_csv(caminho):

    servicos = []
    excluidos = 0
    # utf-8-sig: lê UTF-8 e ignora o BOM, se existir; newline="": o csv trata das quebras de linha
    with open(caminho, encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f, delimiter=";"):      # cada linha vira um dicionário de textos
            r = {k: v.strip() for k, v in r.items()}      # tira espaços das pontas (ex.: " 1985 ")
            estado = MAP_ESTADO.get(r["estado_local"], r["estado_local"])
            if estado != "concluido":                     # regra do enunciado: só concluídos
                excluidos += 1
                continue
            servicos.append((
                "CSV_LOCAL", to_int(r["id_servico_local"]), r["codigo_unidade"],
                to_date(r["data_servico_local"]),
                MAP_PERIODO.get(r["periodo_local"], r["periodo_local"]),
                to_int(r["refeicoes_previstas"]), to_int(r["refeicoes_preparadas"]), to_int(r["refeicoes_servidas"]),
                g_to_kg(r["massa_preparada_g"]), g_to_kg(r["massa_servida_g"]),
                g_to_kg(r["sobra_aproveitada_g"]), g_to_kg(r["desperdicio_g"]),
                to_decimal(r["receita_eur"]), to_decimal(r["custo_direto_eur"]),
            ))
    print(f" CSV - serviços excluídos (não concluídos): {excluidos}")
    return servicos

# 2 CRIAÇÃO DAS TABELAS DE STAGING 

def ensure_staging(conn):
  
    cur = conn.cursor() #cria o objeto SQL 
        # TABELA staging de unidades
    cur.execute("""
        IF OBJECT_ID('stg_unidade','U') IS NULL
        CREATE TABLE stg_unidade (
            CodigoUnidade   CHAR(4)       NOT NULL,
            NomeUnidade     VARCHAR(120)  NOT NULL,
            TipoUnidade     VARCHAR(60)   NOT NULL,
            LugaresSentados SMALLINT      NOT NULL,
            NomeCampus      VARCHAR(120)  NOT NULL,
            Concelho        VARCHAR(80)   NOT NULL,
            Distrito        VARCHAR(80)   NOT NULL,
            Latitude        DECIMAL(9,6)  NOT NULL,
            Longitude       DECIMAL(9,6)  NOT NULL,
            DataInicio      DATE          NOT NULL
        );
        TRUNCATE TABLE stg_unidade;
    """)

    # TABELA staging de serviços
    cur.execute("""
        IF OBJECT_ID('stg_servico','U') IS NULL
        CREATE TABLE stg_servico (
            CodigoOrigem        VARCHAR(12)   NOT NULL,
            IdServicoOrigem     INT           NOT NULL,
            CodigoUnidade       CHAR(4)       NOT NULL,
            DataServico         DATE          NOT NULL,
            CodigoPeriodo       CHAR(3)       NOT NULL,
            RefeicoesPrevistas  INT           NOT NULL,
            RefeicoesPreparadas INT           NOT NULL,
            RefeicoesServidas   INT           NOT NULL,
            MassaPreparadaKg    DECIMAL(12,3) NOT NULL,
            MassaServidaKg      DECIMAL(12,3) NOT NULL,
            SobraAproveitadaKg  DECIMAL(12,3) NOT NULL,
            DesperdicioKg       DECIMAL(12,3) NOT NULL,
            ReceitaEur          DECIMAL(12,2) NOT NULL,
            CustoDiretoEur      DECIMAL(12,2) NOT NULL
        );
        TRUNCATE TABLE stg_servico;
    """)

    conn.commit()

#função para preencher a tabela de staging 
def bulk_load_staging(conn, unidades, servicos):
    cur = conn.cursor()
    cur.fast_executemany = True
    cur.executemany("""
        INSERT INTO stg_unidade (CodigoUnidade, NomeUnidade, TipoUnidade, LugaresSentados,
                                 NomeCampus, Concelho, Distrito, Latitude, Longitude, DataInicio)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    """, unidades)
    cur.executemany("""
        INSERT INTO stg_servico (CodigoOrigem, IdServicoOrigem, CodigoUnidade, DataServico, CodigoPeriodo,
                                 RefeicoesPrevistas, RefeicoesPreparadas, RefeicoesServidas,
                                 MassaPreparadaKg, MassaServidaKg, SobraAproveitadaKg, DesperdicioKg,
                                 ReceitaEur, CustoDiretoEur)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    """, servicos)
    conn.commit()


#insere ou atualiza as dimensões na Dw do SQLServer
def insert_dimensions(conn):

    cur = conn.cursor()
    data_alteracao = DATA_ALTERACAO or date.today().isoformat()   # início das novas versões
    try:

        cur.execute("SET XACT_ABORT ON;") # Garantir o rollback automático se algo falhar

        # ============ DimUnidade (SCD tipo 2): a versão atual é a que tem DataFim = 9999-12-31 ============

        # 1) Unidades novas (ainda sem nenhuma versão): 1.ª versão, desde a data de abertura
        cur.execute("""
            INSERT INTO DimUnidade (CodigoUnidade, NomeUnidade, TipoUnidade, LugaresSentados,
                                    NomeCampus, Concelho, Distrito, Latitude, Longitude, DataInicio)
            SELECT src.CodigoUnidade, src.NomeUnidade, src.TipoUnidade, src.LugaresSentados,
                   src.NomeCampus, src.Concelho, src.Distrito, src.Latitude, src.Longitude, src.DataInicio
            FROM stg_unidade AS src
            WHERE NOT EXISTS (
                SELECT 1 FROM DimUnidade AS u WHERE u.CodigoUnidade = src.CodigoUnidade
            );
        """)

        # 2) Nova versão: campus, tipo ou lugares sentados mudaram em relação à versão atual
        cur.execute("""
            INSERT INTO DimUnidade (CodigoUnidade, NomeUnidade, TipoUnidade, LugaresSentados,
                                    NomeCampus, Concelho, Distrito, Latitude, Longitude, DataInicio)
            SELECT src.CodigoUnidade, src.NomeUnidade, src.TipoUnidade, src.LugaresSentados,
                   src.NomeCampus, src.Concelho, src.Distrito, src.Latitude, src.Longitude,
                   CAST(? AS DATE)
            FROM stg_unidade AS src
            JOIN DimUnidade AS u ON u.CodigoUnidade = src.CodigoUnidade
                                AND u.DataFim = '9999-12-31'
            WHERE u.NomeCampus <> src.NomeCampus
               OR u.TipoUnidade <> src.TipoUnidade
               OR u.LugaresSentados <> src.LugaresSentados;
        """, data_alteracao)

        # 3) Fecha a versão anterior (DataFim = véspera do início da nova)
        cur.execute("""
            UPDATE u
            SET DataFim = DATEADD(DAY, -1, n.DataInicio)
            FROM DimUnidade AS u
            JOIN DimUnidade AS n ON n.CodigoUnidade = u.CodigoUnidade
                                AND n.DataInicio > u.DataInicio
                                AND n.DataFim = '9999-12-31'
            WHERE u.DataFim = '9999-12-31';
        """)

        # 4) IdUnidadeAtual: todas as versões da unidade apontam para a versão atual
        cur.execute("""
            UPDATE u
            SET IdUnidadeAtual = c.IdUnidade
            FROM DimUnidade AS u
            JOIN DimUnidade AS c ON c.CodigoUnidade = u.CodigoUnidade
                                AND c.DataFim = '9999-12-31'
            WHERE u.IdUnidadeAtual IS NULL OR u.IdUnidadeAtual <> c.IdUnidade;
        """)

        # 5) Atributos não analíticos (nome, localização): só UPDATE na versão atual, sem nova versão
        cur.execute("""
            UPDATE u
            SET NomeUnidade = src.NomeUnidade,
                Concelho    = src.Concelho,
                Distrito    = src.Distrito,
                Latitude    = src.Latitude,
                Longitude   = src.Longitude
            FROM DimUnidade AS u
            JOIN stg_unidade AS src ON src.CodigoUnidade = u.CodigoUnidade
            WHERE u.DataFim = '9999-12-31';
        """)

        conn.commit()
    except Exception:
        conn.rollback()
        raise

# atualiza a tabela de factos a partir da tabela de staging

def load_fact(conn, full_reload=False):

    cur = conn.cursor() # cria o objeto SQL para ligação
    if full_reload:    # só apaga os FACTOS (as dimensões ficam intactas)
        cur.execute("IF OBJECT_ID('FatoServico','U') IS NOT NULL TRUNCATE TABLE FatoServico;")

    # Resolve ids dimensionais por chaves naturais e insere os factos que ainda não existem
    cur.execute("""
        INSERT INTO FatoServico (IdTempo, IdUnidade, IdPeriodo, IdOrigem, IdServicoOrigem,
                                 RefeicoesPrevistas, RefeicoesPreparadas, RefeicoesServidas,
                                 MassaPreparadaKg, MassaServidaKg, SobraAproveitadaKg, DesperdicioKg,
                                 ReceitaEur, CustoDiretoEur)
        SELECT
            t.IdTempo,
            u.IdUnidade,
            p.IdPeriodo,
            o.IdOrigem,
            s.IdServicoOrigem,
            s.RefeicoesPrevistas, s.RefeicoesPreparadas, s.RefeicoesServidas,
            s.MassaPreparadaKg, s.MassaServidaKg, s.SobraAproveitadaKg, s.DesperdicioKg,
            s.ReceitaEur, s.CustoDiretoEur
        FROM stg_servico s
        JOIN DimTempo   t ON t.Data = s.DataServico
        JOIN DimUnidade u ON u.CodigoUnidade = s.CodigoUnidade
                         AND s.DataServico BETWEEN u.DataInicio AND u.DataFim
        JOIN DimPeriodo p ON p.CodigoPeriodo = s.CodigoPeriodo
        JOIN DimOrigem  o ON o.CodigoOrigem  = s.CodigoOrigem
        WHERE NOT EXISTS (
            SELECT 1
            FROM FatoServico f
            WHERE f.IdOrigem = o.IdOrigem
              AND f.IdServicoOrigem = s.IdServicoOrigem
        );
    """)
    print(f" Factos inseridos: {cur.rowcount}")
    conn.commit()

#função auxiliar para apagar as tabelas de staging
def erase_stg(conn):

    sql = r"""
         DROP TABLE IF EXISTS dbo.stg_servico;
         DROP TABLE IF EXISTS dbo.stg_unidade;
    """
    cur = conn.cursor()
    cur.execute(sql)
    print("Apaguei as tabelas staging no SQL Server");
    conn.commit()


# Função Main

def main():
    print("1 - Ligação ao MySQL")
    conn = get_mysql_conn() # ligação ao mysql
    unidades, servicos, origens = fetch_from_mysql(conn)
    aberturas = {u[0]: u[9] for u in unidades}   # {"U001": data_abertura, ...}    
    print(f" Dados recolhidos unidades: {len(unidades)} | Serviços concluídos: {len(servicos)}")
    servicos_csv = fetch_from_csv(CSV_PATH)
    print(f" CSV: serviços concluídos lidos: {len(servicos_csv)}")
        # Validação das duas origens
    validos, quarentena = [], []
    for s in servicos + servicos_csv:
        motivo = validar_servico(s, origens, aberturas)
        if motivo:
            quarentena.append((s[0], s[1], motivo))
            print(f"   QUARENTENA ({s[0]}, {s[1]}): {motivo}")
        else:
            validos.append(s)
    print(f" Validação: {len(validos)} válidos | {len(quarentena)} em quarentena")

    validos, quarentena_dup, identicos = remover_duplicados(validos)
    quarentena += quarentena_dup
    print(f" Duplicados: {identicos} idênticos eliminados | {len(quarentena_dup)} registos em quarentena (contraditórios)")
    print(f" Total a carregar: {len(validos)}")

    # registo da quarentena num ficheiro (rastreabilidade)
    with open("quarentena.csv", "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f, delimiter=";")
        w.writerow(["origem", "id_servico", "motivo"])
        w.writerows(quarentena)
        
    print("2 - Ligação ao MsSQL")
    mssql = get_mssql_conn() # chama a função que faz a ligação ao MsSQL, retorna o objeto para o MsSQL
    #erase_stg(mssql) # apaga as tabelas de staging
    try:
        print("3 - Criação das tabelas staging")
        ensure_staging(mssql) # chama a função que cria as tabelas de staging. Deve enviar o onjeto da BD

        print("4 - Preenche as tabelas de staging com as listas")
        bulk_load_staging(mssql, unidades, validos) # chama a função e envia objeto DB e as listas

        print("5 - Faz a inserção ou o update das dimensões")
        insert_dimensions(mssql)
        print("6 - Faz a inserção ou o update da tabela de factos")
        load_fact(mssql, full_reload=False) # False = só insere factos novos (idempotente)
        erase_stg(mssql)    
        print(" ETL concluído com sucesso.")
    finally:
        mssql.close()
#funções de encerramento
if __name__ == "__main__":
    try:
        main()
    except pyodbc.Error as e:
        print("Erro SQL Server:", e)
        sys.exit(1)
    except mysql.Error as e:
        print("Erro MySQL:", e)
        sys.exit(1)

