# Protótipo de Banco de Dados — Grupo 10 (DCC060)

Protótipo web com **2 telas principais**, construído em **Spring Boot 3.5 (Java 21) + jOOQ + Flyway + PostgreSQL 18 + React/Vite**:

1. **Tela 1 (`/` — Inserção de Pedido):** permite escolher um cliente ativo, selecionar uma loja, itens do catálogo, endereço de entrega e forma de pagamento, realizando inserção transacional nas tabelas `pedido` e `item_pedido` via jOOQ (`DSLContext`) e acionando as restrições e regras do banco de dados (`RR03`, `RR04`, `RR09`, `RR10`, `RN01`, `RN07`).
2. **Tela 2 (`/relatorios` — Consulta Parametrizada & Seção 6):**
   - **Consulta parametrizada por loja, status e período (`dataInicio`, `dataFim`, `limit`):** executada exclusivamente com parâmetros vinculados (*bind parameters*) via jOOQ (`PEDIDO.ID_LOJA.eq(idLoja)`, `PEDIDO.STATUS.eq(status)` etc.), **sem concatenação de strings SQL**.
   - **Consultas da Seção 6 (`04_consultas.sql`):** permite executar ao vivo consultas como a **Consulta 5**, **Consulta 6**, **Consulta 7**, **Consulta 8**, **Consulta 9**, **Consulta 10**, **Consulta 11**, **Consulta 12** e **Consulta 13 (CTE)** diretamente sobre a base consolidada no PostgreSQL, com parâmetro opcional de loja via `PreparedStatement` (`?`).
   - **Visão Consolidada:** consulta direta sobre a visão `vw_resumo_financeiro_loja` (`05_visoes.sql`).

---

## Pré-requisitos

- **Docker** e **Docker Compose** (PostgreSQL 18 na porta `5433`)
- **Java 21** e **Maven 3.9+**
- **Node.js 20+** e **npm** (para recompilar o frontend estático, se necessário)

---

## Passo a passo para execução

### 1. Configurar variáveis de ambiente na raiz do repositório

```bash
cp .env.example .env
# Edite .env definindo POSTGRES_PASSWORD (ex.: POSTGRES_PASSWORD=postgres)
```

### 2. Subir o banco PostgreSQL 18 via Docker

A partir da **raiz do repositório**:

```bash
docker compose -f docker/docker-compose.yml down -v
docker compose -f docker/docker-compose.yml up -d
```

> **Importante:** aguarde a carga inicial concluir (`docker logs postgres-dev` exibindo `PostgreSQL init process complete`). Como o `docker-compose.yml` já inicializa `01_esquema.sql` e `02_carga.sql`, o Flyway está configurado com `baselineOnMigrate=true` (`baselineVersion=02`), assumindo a base inicial automaticamente e aplicando `05_visoes.sql`, `06_triggers.sql` e `07_indices.sql` no build (`mvn verify`). Caso já tenha aplicado `05`/`06`/`07` manualmente via `psql` antes, reinicie o banco limpo com:
> ```bash
> docker exec -i postgres-dev psql -U sistemaRoteamento -d postgres -c "DROP DATABASE IF EXISTS roteamento_db;" -c "CREATE DATABASE roteamento_db;"
> ```

### 3. Compilar o Frontend (opcional — gera os arquivos estáticos em `backend/src/main/resources/static`)

```bash
cd grupo10/app/frontend
npm install
npm run build:bd
cd ../../..
```

### 4. Gerar código jOOQ e executar o Backend

```bash
cd grupo10/app/backend
mvn -B clean verify
mvn spring-boot:run
```

O servidor estará disponível em **http://localhost:8080**.

---

## Uso rápido durante a demonstração

- Acesse **http://localhost:8080/** para inserir um novo pedido (selecione cliente no topo, loja aberta, itens, endereço e forma de pagamento).
- Acesse **http://localhost:8080/relatorios** para:
  - Filtrar pedidos por **Loja**, **Status** e **Período** (consulta parametrizada);
  - Abrir a aba **"Consultas da Seção 6 (ao vivo)"** e executar ao menos duas consultas (ex.: **C6 — Lojas com todas formas pag.** e **C13 — Duração > média loja (CTE)**) na hora.
