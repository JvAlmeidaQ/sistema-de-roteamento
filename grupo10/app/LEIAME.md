# Protótipo de Banco de Dados — Grupo 10 (DCC060)

Protótipo web com **2 telas principais**, construído em **Spring Boot 3.5 (Java 21) + jOOQ + Flyway + PostgreSQL 18 + React/Vite**:

1. **Tela 1 (`/` — Inserção de Pedido):** permite escolher um cliente ativo, selecionar uma loja, itens do catálogo, endereço de entrega e forma de pagamento, realizando inserção transacional nas tabelas `pedido` e `item_pedido` via jOOQ (`DSLContext`) e acionando as restrições e regras do banco de dados (`RR03`, `RR04`, `RR09`, `RR10`, `RN01`, `RN07`).
2. **Tela 2 (`/relatorios` — Consulta Parametrizada & Seção 6):**
   - **Consulta parametrizada por loja, status e período (`dataInicio`, `dataFim`, `limit`):** executada exclusivamente com parâmetros vinculados (*bind parameters*) via jOOQ (`PEDIDO.ID_LOJA.eq(idLoja)`, `PEDIDO.STATUS.eq(status)` etc.), **sem concatenação de strings SQL**.
   - **Consultas da Seção 6 (`04_consultas.sql`):** permite executar ao vivo consultas como a **Consulta 5**, **Consulta 6**, **Consulta 7**, **Consulta 8**, **Consulta 9**, **Consulta 10**, **Consulta 11**, **Consulta 12** e **Consulta 13 (CTE)** diretamente sobre a base consolidada no PostgreSQL, com parâmetro opcional de loja via `PreparedStatement` (`?`).
   - **Visão Consolidada:** consulta direta sobre a visão `vw_resumo_financeiro_loja` (`05_visoes.sql`).

---

## Pré-requisitos

- **Docker** (PostgreSQL 18 na porta `5433`) ou **PostgreSQL 18** local
- **Java 21** e **Maven 3.9+**
- **Node.js 20+** e **npm** (obrigatório apenas se clonar via Git; no `grupo10.zip` o frontend já vai pré-compilado)

---

## Opção 1 — Execução via pacote compactado (`grupo10.zip`)

Use esta opção caso tenha recebido apenas o arquivo `grupo10.zip` (sem `docker-compose.yml` nem `.env.example`). Após descompactar o arquivo, entre na pasta **`grupo10/`**:

```bash
unzip grupo10.zip
cd grupo10
```

### 1. Subir o banco PostgreSQL 18 (Docker) e definir a senha

```bash
export POSTGRES_PASSWORD=postgres

docker rm -f postgres-bd 2>/dev/null || true
docker run -d --name postgres-bd \
  -e POSTGRES_USER=sistemaRoteamento \
  -e POSTGRES_PASSWORD="$POSTGRES_PASSWORD" \
  -e POSTGRES_DB=roteamento_db \
  -p 5433:5432 \
  -v "$(pwd)/sql/01_esquema.sql:/docker-entrypoint-initdb.d/01_esquema.sql:ro" \
  -v "$(pwd)/sql/02_carga.sql:/docker-entrypoint-initdb.d/02_carga.sql:ro" \
  postgres:18
```

> **Importante:** aguarde a carga inicial concluir (`docker logs postgres-bd` exibindo `PostgreSQL init process complete`). O Flyway está configurado com `baselineOnMigrate=true` (`baselineVersion=02`), assumindo `01_esquema.sql` e `02_carga.sql` automaticamente e aplicando `05_visoes.sql`, `06_triggers.sql` e `07_indices.sql` durante o build do Maven (`mvn verify`).
>
> *Caso prefira usar um PostgreSQL 18 já instalado localmente (por exemplo, na porta `5432`):* crie o banco `roteamento_db` pertencente ao usuário `sistemaRoteamento`, execute `sql/01_esquema.sql` e `sql/02_carga.sql` via `psql`, exporte `POSTGRES_PASSWORD` e `DB_URL=jdbc:postgresql://localhost:5432/roteamento_db` e passe `-Ddb.url="$DB_URL"` no comando `mvn -B clean verify`.

### 2. Recompilar o Frontend *(opcional no `grupo10.zip`)*

Os arquivos estáticos do frontend (`backend/src/main/resources/static/`) já acompanham o `grupo10.zip`. Só execute os comandos abaixo se desejar recompilar o frontend manualmente:

```bash
cd app/frontend
npm install
npm run build:bd
cd ../..
```

### 3. Gerar código jOOQ e executar o Backend

```bash
cd app/backend
mvn -B clean verify
mvn spring-boot:run
```

> Mantenha `POSTGRES_PASSWORD` exportada no mesmo terminal em que rodar `mvn` (ou passe `-DPOSTGRES_PASSWORD=postgres`). O servidor ficará disponível em **http://localhost:8080**.

---

## Opção 2 — Execução via clone do repositório Git (`branch release/bd`)

Use esta opção se preferir clonar o repositório completo do projeto:

```bash
git clone -b release/bd https://github.com/JvAlmeidaQ/sistema-de-roteamento.git
cd sistema-de-roteamento
```

### 1. Configurar variáveis de ambiente na raiz do repositório

```bash
cp .env.example .env
# Edite .env definindo POSTGRES_PASSWORD (ex.: POSTGRES_PASSWORD=postgres)
```

### 2. Subir o banco PostgreSQL 18 via Docker Compose

A partir da **raiz do repositório**:

```bash
docker compose -f docker/docker-compose.yml down -v
docker compose -f docker/docker-compose.yml up -d
```

> **Importante:** aguarde a carga inicial concluir (`docker logs postgres-dev` exibindo `PostgreSQL init process complete`). Como o `docker-compose.yml` já inicializa `01_esquema.sql` e `02_carga.sql`, o Flyway está configurado com `baselineOnMigrate=true` (`baselineVersion=02`), assumindo a base inicial automaticamente e aplicando `05_visoes.sql`, `06_triggers.sql` e `07_indices.sql` no build (`mvn verify`). Caso já tenha aplicado `05`/`06`/`07` manualmente via `psql` antes, reinicie o banco limpo com:
> ```bash
> docker exec -i postgres-dev psql -U sistemaRoteamento -d postgres -c "DROP DATABASE IF EXISTS roteamento_db;" -c "CREATE DATABASE roteamento_db;"
> ```

### 3. Compilar o Frontend *(obrigatório no clone via Git)*

A pasta `backend/src/main/resources/static/` é ignorada pelo `.gitignore` e precisa ser gerada antes de rodar o backend:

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
