# E6 — Experimentos e Leitura do Plano de Execução (Seção 8.2)

## 1. Objetivo, Ambiente de Reprodução e Metodologia

Avaliar o impacto dos índices secundários definidos em `07_indices.sql` (e da reescrita com CTE na Consulta 13) sobre a **base oficial consolidada da E4** (`01_esquema.sql` + `02_carga.sql`), comparando planos de execução via `EXPLAIN (ANALYZE, BUFFERS)` **antes** e **depois** da aplicação de `07_indices.sql`.

- **Ambiente de reprodução:**
  - **SGBD:** PostgreSQL **`18.7`** (`postgres:18` via Docker Compose)
  - **Parâmetros de memória ativos:** `shared_buffers = 128MB`, `work_mem = 4MB`
  - **Metodologia de medição:** execução de `VACUUM ANALYZE;` nas duas fases (para alinhar mapa de visibilidade e estatísticas), **1 execução de aquecimento (warm-up)** seguida de **5 rodadas medidas** com buffer totalmente aquecido (`shared read=0` em ambas as fases, evitando viés de cache frio vs. cache quente), reportando a **mediana** do `Execution Time`.
  - **Nota sobre custos e cardinalidades:** o campo `cost` do PostgreSQL é uma **unidade arbitrária** (estimativa combinada de I/O e CPU usada apenas pelo planejador para comparar planos alternativos), **não correspondendo a milissegundos**. Sempre que relevante, relacionamos também linhas estimadas (`rows=...`) versus linhas reais (`actual rows=...`).
- **Volume da base oficial (`02_carga.sql`):**
  - `historico_pedido`: **656.757** linhas (maior tabela do esquema)
  - `item_pedido`: **404.714** linhas
  - `pedido`: **200.000** linhas
  - `historico_entrega`: **137.220** linhas
  - `entrega`: **51.315** linhas
  - `rota`: **14.366** linhas
  - `produto`: **600** linhas
  - `telefone`: **495** linhas

---

## 2. Resumo Comparativo (Mediana de 5 Rodadas Aquecidas — PostgreSQL 18.7)

| Consulta | Linhas na tabela | Tempo sem índice (mediana) | Tempo com índice (mediana) | Operação antes | Operação depois |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Consulta 5 (produtos ativos acima da média da loja — Catálogo) | `produto`: 600 | 3,674 ms | 2,990 ms | `Bitmap Heap Scan` (`uq_produto_loja_produto`) em `p2` | `Index Only Scan` (`idx_produto_loja_preco`, `Heap Fetches: 0`) em `p2` |
| Consulta 6 (lojas com pedidos concluídos em todas as formas de pagamento — Comércio) | `pedido`: 200.000 | 24,071 ms | 4,692 ms | `Parallel Seq Scan` + `Seq Scan` em `pedido` | `Index Only Scan` (`idx_pedido_concluido_loja_forma`) em `pedido` |
| Consulta 9 (rotas com menos de duas entregas vinculadas — Logística) | `entrega`: 51.315 / `rota`: 14.366 | 12,022 ms | 12,328 ms | `Hash Right Join` (`Seq Scan` em `entrega` e `rota`) | `Merge Left Join` (`Index Scan` via `pk_rota` e `idx_entrega_rota`) |
| Consulta 10 (entregadores com entregas ativas atrasadas — Logística) | `entrega`: 51.315 / `rota`: 14.366 | 4,091 ms | 1,420 ms | `Seq Scan` em `entrega` | `Bitmap Index Scan` (`idx_entrega_ativa_previsao_pedido`) + `Bitmap Heap Scan` |
| Consulta 11 (pedidos aceitos sem registro de pagamento — Auditoria) | `historico_pedido`: 656.757 | 62,885 ms | 61,139 ms | `Parallel Seq Scan` em `historico_pedido` (`hp_aceito` e `hp_pago`) | `Bitmap Index Scan` + `Parallel Bitmap Heap Scan` em `hp_pago`; `Parallel Seq Scan` mantido em `hp_aceito` |
| Consulta 12 (entregas concluídas após a previsão — Auditoria) | `historico_entrega`: 137.220 / `entrega`: 51.315 | 18,567 ms | 13,870 ms | `Seq Scan` em `historico_entrega` | `Bitmap Index Scan` (`idx_historico_entrega_status_data_hora`) + `Bitmap Heap Scan` |
| Consulta 13 — original (subconsulta correlacionada, sem índice — Auditoria) | `historico_pedido`: 656.757 / `pedido`: 200.000 | Cancelada em 60 s (`statement_timeout`) | — | `SubPlan 1` correlacionado (`Parallel Seq Scan` repetido por pedido) | *(Substituída pela reescrita com CTE abaixo)* |
| Consulta 13 — reescrita com CTE (sem índice secundário — Auditoria) | `historico_pedido`: 656.757 / `pedido`: 200.000 | 55,306 ms | — | `Parallel Hash Join` com `Parallel Seq Scan` em `hp_ini` e `hp_fim` | *(Base de comparação para o índice abaixo)* |
| Consulta 13 — reescrita com CTE e índice (`idx_historico_pedido_status_data_hora`) | `historico_pedido`: 656.757 / `pedido`: 200.000 | 55,306 ms | 52,579 ms | `Parallel Seq Scan` em `hp_ini` e `hp_fim` | `Bitmap Index Scan` + `Parallel Bitmap Heap Scan` em `hp_fim`; `Parallel Seq Scan` mantido em `hp_ini` |
| Teste — índice não utilizado em tabela pequena (`telefone` por `tipo = 'celular'`) | `telefone`: 495 | 0,089 ms | 0,100 ms | `Seq Scan` em `telefone` | `Seq Scan` em `telefone` (`idx_telefone_tipo` ignorado) |

---

## 3. Análise dos Planos de Execução

### 3.1 Consulta 6 — Lojas com pedidos concluídos em todas as formas de pagamento (Comércio e Finanças)

- **Índice envolvido:** `idx_pedido_concluido_loja_forma` (B-tree parcial em `pedido(id_loja, forma_pagamento) WHERE status = 'concluido'`).
- **O que mudou no plano:**
  - **Antes:** `Parallel Seq Scan on pedido` para listar as formas distintas e `Seq Scan on pedido p` (via `hashed SubPlan 2`), lendo `6.069` blocos de buffer (`cost=5541.70..33330.44`, mediana real **`24,071 ms`**).
  - **Depois (com mapa de visibilidade atualizado):** Ambos os acessos passam a `Index Only Scan using idx_pedido_concluido_loja_forma`, lendo apenas **`809` blocos** de `pedido` (`cost=758.30..758.45`, mediana real **`4,692 ms`** — **~5,1x** mais rápido).
- **Custo estimado vs. real (linhas e tempo):** o custo estimado caiu **~97,7%** (`33.330,44` $\rightarrow$ `758,45`), enquanto o tempo real caiu **~80,5%** (`24,071 ms` $\rightarrow$ `4,692 ms`). Em cardinalidade, o planejador estimou `rows=60` lojas no resultado final, enquanto o retorno real foi `rows=90.00` (diferença decorrente da estimativa padrão de anti-join duplo), mas sem prejudicar a escolha ótima do `Index Only Scan`.

*Os planos completos (`EXPLAIN (ANALYZE, BUFFERS)`) antes e depois constam na Seção 4 abaixo.*

---

### 3.2 Consulta 5 e Consulta 9 — Índice em Catálogo e Junção Ordenada em Logística

- **Consulta 5 (`produto`: 600 linhas, `idx_produto_loja_preco`):** o custo estimado da consulta caiu de `9874.45` para `3507.19` porque `SubPlan 1` e `SubPlan 2` (cálculo da média de preços por loja) migraram de `Bitmap Heap Scan` sobre `uq_produto_loja_produto` para **`Index Only Scan using idx_produto_loja_preco`** (`Heap Fetches: 0`). A mediana real caiu de `3,674 ms` para **`2,990 ms`** (-18,6%), ganho contido pelo pequeno tamanho da tabela (600 produtos). Em `produto_categoria`, confirmou-se via `EXPLAIN` que a PK `(id_produto, id_categoria)` já realiza a busca de `id_produto` em ~2 linhas (`cost=4.29..8.53`), dispensando índice adicional sobre `(id_loja, id_produto, id_categoria)`.
- **Consulta 9 (`entrega`: 51.315 / `rota`: 14.366, `idx_entrega_rota`):** o plano mudou estruturalmente de `Hash Right Join` (`cost=2224.97..2236.94`) para `GroupAggregate` sobre `Merge Left Join` percorrendo `pk_rota` e `idx_entrega_rota` já ordenados por `id_rota`, derrubando o custo de inicialização de `2224.97` para `0.57` (sem alocação de tabela hash). Entretanto, em tempo real com cache aquecido, a mediana ficou **praticamente inalterada** (`12,022 ms` antes vs. `12,328 ms` depois), pois a consulta ainda precisa varrer e agrupar todas as 14.366 rotas (`rows=4789` estimadas vs. `1.00` linha retornada após `HAVING COUNT(e.id_entrega) < 2`). O maior benefício prático de `idx_entrega_rota` ocorre nas verificações pontuais por rota do gatilho da `RN02`.

---

### 3.3 Consulta 10 — Entregadores com entregas ativas atrasadas (Logística)

- **Índice envolvido:** `idx_entrega_ativa_previsao_pedido` (B-tree parcial em `entrega(previsao_entrega, id_pedido) WHERE status IN ('aceita', 'a_caminho')`).
- **O que mudou no plano:**
  - **Antes:** `Seq Scan on entrega e` (`cost=0.00..1305.01`, `Buffers: shared hit=407`), descartando 51.123 das 51.315 linhas para filtrar as 192 entregas atrasadas (estimativa do planejador: `rows=169`~`185` vs. real `192`). Mediana: **`4,091 ms`**.
  - **Depois:** `Bitmap Index Scan on idx_entrega_ativa_previsao_pedido` (`cost=0.00..9.41`, `Buffers: shared hit=1`) + `Bitmap Heap Scan on entrega e` (`Heap Blocks: exact=4`, apenas **5 páginas** lidas no total). Mediana: **`1,420 ms`**.
- **Custo estimado vs. tempo real:** custo total caiu ~58,2% (`1683.23` $\rightarrow$ `703.97`) e a mediana do tempo real caiu **~65,3%** (~2,9x mais rápido), reflexo direto da redução de `407` para `5` páginas lidas em `entrega`.

---

### 3.4 Consultas 11 e 12 — Trilha Cronológica e SLA em Tabelas de Auditoria

- **Consulta 11 (`historico_pedido`: 656.757 linhas, `idx_historico_pedido_status_data_hora`):**
  - **Observação honesta:** a mediana passou de **`62,885 ms`** para **`61,139 ms`** — **praticamente inalterado** (`-2,8%`, dentro da oscilação normal entre rodadas `[57,57 ms .. 66,08 ms]`).
  - **Motivo no plano:** apenas o lado `hp_pago` (`status = 'pago'`, 114.060 linhas = ~17,4% da tabela) mudou de `Parallel Seq Scan` (`7604.61`) para `Bitmap Index Scan` + `Parallel Bitmap Heap Scan` (`cost=2570.92..7331.86`). Como o outro lado (`hp_aceito`, 142.814 linhas = ~21,7%) continua usando `Parallel Seq Scan` (custo `7604.61`) e o anti-join paralelo sobre grande volume domina a execução, o ganho líquido de tempo é residual.
- **Consulta 12 (`historico_entrega`: 137.220 / `entrega`: 51.315, `idx_historico_entrega_status_data_hora`):**
  - **Antes vs. depois com cache igualmente aquecido (`shared read=0` em ambas as fases):** `historico_entrega he` deixou de executar `Seq Scan` (`875` blocos lidos, `cost=0.00..2590.25`) e passou para `Bitmap Index Scan` + `Bitmap Heap Scan` (`295` blocos lidos — apenas `183` do heap + `112` do índice, `cost=671.14..1905.36`). A mediana caiu de **`18,567 ms`** para **`13,870 ms`** (**`-25,3%`**), já descontado qualquer efeito de cache frio.

---

### 3.5 Consulta 13 — Devolutiva da E5: Subconsulta Correlacionada vs. CTE e Índice (Auditoria)

Este caso analisa a Consulta 13 sobre a maior tabela do banco (`historico_pedido`: **656.757 linhas**) combinada com `pedido` (**200.000 linhas**).

1. **Versão original (subconsulta correlacionada no `WHERE`, sem índice) no PostgreSQL 18.7:**
   - Executada com `SET statement_timeout = '60s';`, a consulta foi **cancelada ao atingir o limite de 60 s** (`ERROR: canceling statement due to statement timeout`).
   - O `EXPLAIN` explica o motivo: o otimizador gera um `Join Filter` chamando `SubPlan 1` (`Aggregate`, `cost=14984.06..14984.07`) por pedido concluído externo (`28.539` linhas), repetindo `Parallel Seq Scan on historico_pedido hp2_fim` milhares de vezes. Vale notar que o custo de cabeçalho estimado pelo planejador (`30749.58`) aparenta ser baixo apenas quando comparado ao custo unitário de um único `SubPlan`, ilustrando por que unidades arbitrárias de custo por subplano não devem ser lidas diretamente como tempo absoluto de parede.
2. **Reescrita com CTE `duracoes_pedidos` + subconsulta agregada no `FROM` (sem índice, PG 18.7):**
   - Calcula a duração dos `28.539` pedidos concluídos **uma única vez** em memória (`2.040 kB`), eliminando o `SubPlan` por linha e devolvendo **5.745 linhas**. Mediana de 5 rodadas: **`55,306 ms`** (saiu do timeout de 60 s para menos de 56 ms).
3. **Reescrita com CTE + `idx_historico_pedido_status_data_hora` (PG 18.7):**
   - O filtro seletivo `hp_fim.status = 'concluido'` (`28.539` de `656.757` linhas = **~4,3%**) passa de `Parallel Seq Scan` (`cost=0.00..7604.61`) para **`Bitmap Index Scan`** + **`Parallel Bitmap Heap Scan`** (`cost=689.98..5028.25`, `113` blocos de índice + heap reduzido).
   - A mediana caiu de `55,306 ms` para **`52,579 ms`** (**`-4,9%`**). O ganho apenas do índice sobre a versão CTE é modesto porque os outros dois ramos do `Parallel Hash Join` continuam percorrendo `hp_ini` (`200.000` linhas `'solicitado'`) e `pedido` (`200.000` linhas) sequencialmente — o salto estrutural de desempenho veio da eliminação da subconsulta correlacionada pela CTE.

---

### 3.6 Casos em que o Índice Criado NÃO é Utilizado

1. **Caso em tabela de grande volume (`historico_pedido` — 656.757 linhas, Consultas 11 e 13):**
   - Embora `idx_historico_pedido_status_data_hora` seja utilizado quando o filtro é seletivo (`status = 'concluido'` com **~4,3%** das linhas na Consulta 13, e `status = 'pago'` com **~17,4%** na Consulta 11), o otimizador **descarta o mesmo índice** nas varreduras de **`hp_aceito`** (`status = 'aceito'`: **142.814 / 656.757 = ~21,7%**) na Consulta 11 e **`hp_ini`** (`status = 'solicitado'`: **200.000 / 656.757 = ~30,5%**) na Consulta 13, optando por **`Parallel Seq Scan`**.
   - **Motivo:** quando o predicado seleciona mais de ~20% de uma tabela grande distribuída por todas as páginas físicas (`4.184` blocos em `historico_pedido`), montar o bitmap e ler quase todas as páginas do heap tem custo superior à leitura sequencial paralela contígua.
2. **Caso em tabela pequena (`telefone` — 495 linhas, `idx_telefone_tipo`):**
   - Na consulta `SELECT id_pessoa, numero FROM telefone WHERE tipo = 'celular'`, o índice `idx_telefone_tipo` é ignorado tanto antes quanto depois (`Seq Scan on telefone`, mediana `0,089 ms` antes vs. `0,100 ms` depois, `cost=0.00..10.19`).
   - **Motivo:** `'celular'` representa **300 das 495 linhas (~60,6%)** e a tabela inteira cabe em apenas **4 páginas** (`Buffers: shared hit=4`), tornando a leitura sequencial sempre mais barata que descer na árvore B.

---

## 4. Planos de Execução Completos (`EXPLAIN (ANALYZE, BUFFERS)`)

### 4.1 Antes da Criação dos Índices (`07_indices.sql`)

```text
[C5] runs=[4.057, 1.884, 1.869, 3.961, 3.674] | median=3.674 ms
                                                                          QUERY PLAN                                                                           
---------------------------------------------------------------------------------------------------------------------------------------------------------------
 Incremental Sort  (cost=82.66..9874.45 rows=190 width=104) (actual time=0.682..3.545 rows=225.00 loops=1)
   Sort Key: l.id_loja, p.preco DESC
   Presorted Key: l.id_loja
   Full-sort Groups: 7  Sort Method: quicksort  Average Memory: 28kB  Peak Memory: 28kB
   Buffers: shared hit=2444
   ->  Merge Join  (cost=0.42..9868.35 rows=190 width=104) (actual time=0.065..3.416 rows=225.00 loops=1)
         Merge Cond: (p.id_loja = l.id_loja)
         Buffers: shared hit=2441
         ->  Index Scan using uq_produto_loja_produto on produto p  (cost=0.28..7494.02 rows=190 width=51) (actual time=0.049..2.424 rows=225.00 loops=1)
               Filter: (ativo AND (preco > (SubPlan 2)))
               Rows Removed by Filter: 375
               Index Searches: 1
               Buffers: shared hit=1751
               SubPlan 2
                 ->  Aggregate  (cost=12.39..12.40 rows=1 width=32) (actual time=0.004..0.004 rows=1.00 loops=570)
                       Buffers: shared hit=1738
                       ->  Bitmap Heap Scan on produto p2_1  (cost=4.31..12.38 rows=5 width=6) (actual time=0.002..0.002 rows=5.00 loops=570)
                             Recheck Cond: (id_loja = p.id_loja)
                             Heap Blocks: exact=598
                             Buffers: shared hit=1738
                             ->  Bitmap Index Scan on uq_produto_loja_produto  (cost=0.00..4.31 rows=5 width=0) (actual time=0.001..0.001 rows=5.00 loops=570)
                                   Index Cond: (id_loja = p.id_loja)
                                   Index Searches: 570
                                   Buffers: shared hit=1140
         ->  Index Scan using pk_loja on loja l  (cost=0.14..14.94 rows=120 width=29) (actual time=0.006..0.035 rows=120.00 loops=1)
               Index Searches: 1
               Buffers: shared hit=3
         SubPlan 1
           ->  Aggregate  (cost=12.39..12.40 rows=1 width=32) (actual time=0.004..0.004 rows=1.00 loops=225)
                 Buffers: shared hit=687
                 ->  Bitmap Heap Scan on produto p2  (cost=4.31..12.38 rows=5 width=6) (actual time=0.002..0.002 rows=5.00 loops=225)
                       Recheck Cond: (id_loja = p.id_loja)
                       Heap Blocks: exact=237
                       Buffers: shared hit=687
                       ->  Bitmap Index Scan on uq_produto_loja_produto  (cost=0.00..4.31 rows=5 width=0) (actual time=0.001..0.001 rows=5.00 loops=225)
                             Index Cond: (id_loja = p.id_loja)
                             Index Searches: 225
                             Buffers: shared hit=450
 Planning:
   Buffers: shared hit=192
 Planning Time: 0.673 ms
 Execution Time: 3.674 ms
(42 rows)

[C6] runs=[20.384, 25.246, 24.071, 21.818, 25.307] | median=24.071 ms
                                                                        QUERY PLAN                                                                         
-----------------------------------------------------------------------------------------------------------------------------------------------------------
 Nested Loop Anti Join  (cost=5541.70..33330.44 rows=60 width=44) (actual time=25.014..25.155 rows=90.00 loops=1)
   Join Filter: (NOT (ANY ((l.id_loja = (hashed SubPlan 2).col1) AND (pedido.forma_pagamento = (hashed SubPlan 2).col2))))
   Rows Removed by Join Filter: 360
   Buffers: shared hit=6069
   ->  Index Scan using pk_loja on loja l  (cost=0.14..14.94 rows=120 width=44) (actual time=0.013..0.026 rows=120.00 loops=1)
         Index Searches: 1
         Buffers: shared hit=3
   ->  Materialize  (cost=5541.56..5542.40 rows=4 width=4) (actual time=0.088..0.089 rows=3.25 loops=120)
         Storage: Memory  Maximum Storage: 17kB
         Buffers: shared hit=3037
         ->  Unique  (cost=5541.56..5542.38 rows=4 width=4) (actual time=10.572..10.650 rows=4.00 loops=1)
               Buffers: shared hit=3037
               ->  Gather Merge  (cost=5541.56..5542.36 rows=7 width=4) (actual time=10.571..10.646 rows=8.00 loops=1)
                     Workers Planned: 1
                     Workers Launched: 1
                     Buffers: shared hit=3037
                     ->  Sort  (cost=4541.55..4541.56 rows=4 width=4) (actual time=8.719..8.720 rows=4.00 loops=2)
                           Sort Key: pedido.forma_pagamento
                           Sort Method: quicksort  Memory: 25kB
                           Buffers: shared hit=3037
                           Worker 0:  Sort Method: quicksort  Memory: 25kB
                           ->  HashAggregate  (cost=4541.47..4541.51 rows=4 width=4) (actual time=8.693..8.694 rows=4.00 loops=2)
                                 Group Key: pedido.forma_pagamento
                                 Batches: 1  Memory Usage: 32kB
                                 Buffers: shared hit=3029
                                 Worker 0:  Batches: 1  Memory Usage: 32kB
                                 ->  Parallel Seq Scan on pedido  (cost=0.00..4499.59 rows=16753 width=4) (actual time=0.015..7.506 rows=14269.50 loops=2)
                                       Filter: (status = 'concluido'::status_pedido)
                                       Rows Removed by Filter: 85730
                                       Buffers: shared hit=3029
   SubPlan 2
     ->  Seq Scan on pedido p  (cost=0.00..5529.00 rows=28480 width=12) (actual time=0.016..11.608 rows=28539.00 loops=1)
           Filter: (status = 'concluido'::status_pedido)
           Rows Removed by Filter: 171461
           Buffers: shared hit=3029
 Planning:
   Buffers: shared hit=151
 Planning Time: 0.636 ms
 Execution Time: 25.307 ms
(39 rows)


[C9] runs=[11.735, 12.022, 11.222, 13.108, 13.439] | median=12.022 ms
                                                              QUERY PLAN                                                              
--------------------------------------------------------------------------------------------------------------------------------------
 Sort  (cost=2224.97..2236.94 rows=4789 width=40) (actual time=13.250..13.255 rows=1.00 loops=1)
   Sort Key: r.id_rota
   Sort Method: quicksort  Memory: 25kB
   Buffers: shared hit=516
   ->  HashAggregate  (cost=1740.68..1932.23 rows=4789 width=40) (actual time=12.472..13.236 rows=1.00 loops=1)
         Group Key: r.id_rota
         Filter: (count(e.id_entrega) < 2)
         Batches: 1  Memory Usage: 1561kB
         Rows Removed by Filter: 14365
         Buffers: shared hit=513
         ->  Hash Right Join  (cost=429.24..1484.11 rows=51315 width=32) (actual time=1.807..8.130 rows=28731.00 loops=1)
               Hash Cond: (e.id_rota = r.id_rota)
               Buffers: shared hit=513
               ->  Seq Scan on entrega e  (cost=0.00..920.15 rows=51315 width=16) (actual time=0.005..1.499 rows=51315.00 loops=1)
                     Buffers: shared hit=407
               ->  Hash  (cost=249.66..249.66 rows=14366 width=24) (actual time=1.760..1.760 rows=14366.00 loops=1)
                     Buckets: 16384  Batches: 1  Memory Usage: 913kB
                     Buffers: shared hit=106
                     ->  Seq Scan on rota r  (cost=0.00..249.66 rows=14366 width=24) (actual time=0.006..0.624 rows=14366.00 loops=1)
                           Buffers: shared hit=106
 Planning:
   Buffers: shared hit=146
 Planning Time: 0.367 ms
 Execution Time: 13.439 ms
(24 rows)


[C10] runs=[5.647, 4.716, 3.719, 4.091, 3.319] | median=4.091 ms
                                                                     QUERY PLAN                                                                     
----------------------------------------------------------------------------------------------------------------------------------------------------
 Merge Join  (cost=1678.31..1683.47 rows=120 width=22) (actual time=3.209..3.251 rows=96.00 loops=1)
   Merge Cond: (p.id_pessoa = en.id_pessoa)
   Buffers: shared hit=517
   ->  Merge Join  (cost=1671.96..1681.86 rows=120 width=30) (actual time=3.188..3.214 rows=96.00 loops=1)
         Merge Cond: (p.id_pessoa = r.id_entregador)
         Buffers: shared hit=516
         ->  Index Scan using pk_pessoa on pessoa p  (cost=0.15..19.65 rows=300 width=22) (actual time=0.005..0.012 rows=97.00 loops=1)
               Index Searches: 1
               Buffers: shared hit=3
         ->  Sort  (cost=1671.82..1672.12 rows=120 width=8) (actual time=3.178..3.182 rows=96.00 loops=1)
               Sort Key: r.id_entregador
               Sort Method: quicksort  Memory: 25kB
               Buffers: shared hit=513
               ->  HashAggregate  (cost=1666.47..1667.67 rows=120 width=8) (actual time=3.160..3.166 rows=96.00 loops=1)
                     Group Key: r.id_entregador
                     Batches: 1  Memory Usage: 32kB
                     Buffers: shared hit=513
                     ->  Hash Join  (cost=1307.48..1665.98 rows=197 width=8) (actual time=2.238..3.141 rows=192.00 loops=1)
                           Hash Cond: (r.id_rota = e.id_rota)
                           Buffers: shared hit=513
                           ->  Seq Scan on rota r  (cost=0.00..249.66 rows=14366 width=16) (actual time=0.004..0.380 rows=14366.00 loops=1)
                                 Buffers: shared hit=106
                           ->  Hash  (cost=1305.01..1305.01 rows=197 width=8) (actual time=2.223..2.224 rows=192.00 loops=1)
                                 Buckets: 1024  Batches: 1  Memory Usage: 16kB
                                 Buffers: shared hit=407
                                 ->  Seq Scan on entrega e  (cost=0.00..1305.01 rows=197 width=8) (actual time=0.007..2.209 rows=192.00 loops=1)
                                       Filter: ((status = ANY ('{aceita,a_caminho}'::status_entrega[])) AND (previsao_entrega < CURRENT_TIMESTAMP))
                                       Rows Removed by Filter: 51123
                                       Buffers: shared hit=407
   ->  Sort  (cost=6.34..6.64 rows=120 width=8) (actual time=0.018..0.021 rows=96.00 loops=1)
         Sort Key: en.id_pessoa
         Sort Method: quicksort  Memory: 25kB
         Buffers: shared hit=1
         ->  Seq Scan on entregador en  (cost=0.00..2.20 rows=120 width=8) (actual time=0.004..0.008 rows=120.00 loops=1)
               Buffers: shared hit=1
 Planning:
   Buffers: shared hit=281
 Planning Time: 0.598 ms
 Execution Time: 3.319 ms
(39 rows)


[C11] runs=[62.11, 77.028, 62.885, 64.254, 62.083] | median=62.885 ms
                                                                                  QUERY PLAN                                                                                  
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
 Gather Merge  (cost=24095.30..29092.91 rows=43850 width=32) (actual time=56.710..61.320 rows=28754.00 loops=1)
   Workers Planned: 1
   Workers Launched: 1
   Buffers: shared hit=6993 read=4420
   ->  Sort  (cost=23095.29..23159.77 rows=25794 width=32) (actual time=54.741..55.463 rows=14377.00 loops=2)
         Sort Key: hp_aceito.data_hora DESC, p.id_pedido
         Sort Method: quicksort  Memory: 1055kB
         Buffers: shared hit=6993 read=4420
         Worker 0:  Sort Method: quicksort  Memory: 1061kB
         ->  Parallel Hash Join  (cost=16451.14..21205.26 rows=25794 width=32) (actual time=40.304..52.359 rows=14377.00 loops=2)
               Hash Cond: (p.id_pedido = hp_aceito.id_pedido)
               Buffers: shared hit=6977 read=4420
               ->  Parallel Seq Scan on pedido p  (cost=0.00..4205.47 rows=117647 width=24) (actual time=0.007..3.558 rows=100000.00 loops=2)
                     Buffers: shared hit=3029
               ->  Parallel Hash  (cost=16222.75..16222.75 rows=18271 width=16) (actual time=40.080..40.169 rows=14377.00 loops=2)
                     Buckets: 65536  Batches: 1  Memory Usage: 1888kB
                     Buffers: shared hit=3948 read=4420
                     ->  Parallel Hash Anti Join  (cost=8178.58..16222.75 rows=18271 width=16) (actual time=21.279..38.280 rows=14377.00 loops=2)
                           Hash Cond: (hp_aceito.id_pedido = hp_pago.id_pedido)
                           Buffers: shared hit=3948 read=4420
                           ->  Parallel Seq Scan on historico_pedido hp_aceito  (cost=0.00..7604.61 rows=60048 width=16) (actual time=1.126..10.089 rows=71407.00 loops=2)
                                 Filter: (status = 'aceito'::status_pedido)
                                 Rows Removed by Filter: 256972
                                 Buffers: shared hit=2068 read=2116
                           ->  Parallel Hash  (cost=7604.61..7604.61 rows=45918 width=8) (actual time=19.767..19.768 rows=57030.00 loops=2)
                                 Buckets: 131072  Batches: 1  Memory Usage: 5504kB
                                 Buffers: shared hit=1880 read=2304
                                 ->  Parallel Seq Scan on historico_pedido hp_pago  (cost=0.00..7604.61 rows=45918 width=8) (actual time=1.178..12.332 rows=57030.00 loops=2)
                                       Filter: (status = 'pago'::status_pedido)
                                       Rows Removed by Filter: 271348
                                       Buffers: shared hit=1880 read=2304
 Planning:
   Buffers: shared hit=193
 Planning Time: 0.704 ms
 Execution Time: 62.083 ms
(35 rows)


[C12] runs=[14.36, 18.567, 21.031, 14.275, 21.595] | median=18.567 ms
                                                                  QUERY PLAN                                                                   
-----------------------------------------------------------------------------------------------------------------------------------------------
 Sort  (cost=4719.64..4743.30 rows=9464 width=64) (actual time=21.251..21.382 rows=5745.00 loops=1)
   Sort Key: (round((EXTRACT(epoch FROM (he.data_hora - e.previsao_entrega)) / 60.0), 2)) DESC, e.id_entrega
   Sort Method: quicksort  Memory: 507kB
   Buffers: shared hit=1288
   ->  Hash Join  (cost=2945.14..4094.63 rows=9464 width=64) (actual time=8.779..19.986 rows=5745.00 loops=1)
         Hash Cond: (e.id_entrega = he.id_entrega)
         Join Filter: (he.data_hora > e.previsao_entrega)
         Rows Removed by Join Filter: 22794
         Buffers: shared hit=1282
         ->  Seq Scan on entrega e  (cost=0.00..920.15 rows=51315 width=24) (actual time=0.013..1.676 rows=51315.00 loops=1)
               Buffers: shared hit=407
         ->  Hash  (cost=2590.25..2590.25 rows=28391 width=16) (actual time=8.639..8.640 rows=28539.00 loops=1)
               Buckets: 32768  Batches: 1  Memory Usage: 1594kB
               Buffers: shared hit=875
               ->  Seq Scan on historico_entrega he  (cost=0.00..2590.25 rows=28391 width=16) (actual time=4.477..6.151 rows=28539.00 loops=1)
                     Filter: (status = 'entregue'::status_entrega)
                     Rows Removed by Filter: 108681
                     Buffers: shared hit=875
 Planning:
   Buffers: shared hit=255
 Planning Time: 0.711 ms
 Execution Time: 21.595 ms
(22 rows)


[C13_CTE] runs=[58.895, 55.306, 54.488, 57.158, 54.957] | median=55.306 ms
                                                                                  QUERY PLAN                                                                                  
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
 Sort  (cost=26353.78..26377.29 rows=9403 width=64) (actual time=54.121..54.575 rows=5745.00 loops=1)
   Sort Key: (round((dp.duracao_segundos / 60.0), 2)) DESC, dp.id_pedido
   Sort Method: quicksort  Memory: 507kB
   Buffers: shared hit=11403
   CTE duracoes_pedidos
     ->  Gather  (cost=13471.18..24339.05 rows=28210 width=64) (actual time=27.393..38.205 rows=28539.00 loops=1)
           Workers Planned: 2
           Workers Launched: 2
           Buffers: shared hit=11397
           ->  Parallel Hash Join  (cost=12471.18..20518.05 rows=11754 width=64) (actual time=24.739..38.933 rows=9513.00 loops=3)
                 Hash Cond: (hp_ini.id_pedido = p.id_pedido)
                 Buffers: shared hit=11397
                 ->  Parallel Seq Scan on historico_pedido hp_ini  (cost=0.00..7604.61 rows=83828 width=16) (actual time=0.012..8.782 rows=66666.67 loops=3)
                       Filter: (status = 'solicitado'::status_pedido)
                       Rows Removed by Filter: 152252
                       Buffers: shared hit=4184
                 ->  Parallel Hash  (cost=12264.98..12264.98 rows=16496 width=32) (actual time=22.512..22.515 rows=9513.00 loops=3)
                       Buckets: 32768  Batches: 1  Memory Usage: 2112kB
                       Buffers: shared hit=7213
                       ->  Parallel Hash Join  (cost=7750.67..12264.98 rows=16496 width=32) (actual time=10.291..20.548 rows=9513.00 loops=3)
                             Hash Cond: (p.id_pedido = hp_fim.id_pedido)
                             Buffers: shared hit=7213
                             ->  Parallel Seq Scan on pedido p  (cost=0.00..4205.47 rows=117647 width=16) (actual time=0.010..3.290 rows=66666.67 loops=3)
                                   Buffers: shared hit=3029
                             ->  Parallel Hash  (cost=7604.61..7604.61 rows=11685 width=16) (actual time=10.240..10.240 rows=9513.00 loops=3)
                                   Buckets: 32768  Batches: 1  Memory Usage: 1632kB
                                   Buffers: shared hit=4184
                                   ->  Parallel Seq Scan on historico_pedido hp_fim  (cost=0.00..7604.61 rows=11685 width=16) (actual time=0.859..8.637 rows=9513.00 loops=3)
                                         Filter: (status = 'concluido'::status_pedido)
                                         Rows Removed by Filter: 209406
                                         Buffers: shared hit=4184
   ->  Hash Join  (cost=707.50..1394.18 rows=9403 width=64) (actual time=45.655..50.819 rows=5745.00 loops=1)
         Hash Cond: (dp.id_loja = duracoes_pedidos.id_loja)
         Join Filter: (dp.duracao_segundos > (avg(duracoes_pedidos.duracao_segundos)))
         Rows Removed by Join Filter: 22794
         Buffers: shared hit=11397
         ->  CTE Scan on duracoes_pedidos dp  (cost=0.00..564.20 rows=28210 width=64) (actual time=27.398..28.416 rows=28539.00 loops=1)
               Storage: Memory  Maximum Storage: 2040kB
               Buffers: shared hit=3637
         ->  Hash  (cost=706.38..706.38 rows=90 width=40) (actual time=18.222..18.222 rows=90.00 loops=1)
               Buckets: 1024  Batches: 1  Memory Usage: 13kB
               Buffers: shared hit=7760
               ->  HashAggregate  (cost=705.25..706.38 rows=90 width=40) (actual time=18.192..18.211 rows=90.00 loops=1)
                     Group Key: duracoes_pedidos.id_loja
                     Batches: 1  Memory Usage: 56kB
                     Buffers: shared hit=7760
                     ->  CTE Scan on duracoes_pedidos  (cost=0.00..564.20 rows=28210 width=40) (actual time=0.001..13.934 rows=28539.00 loops=1)
                           Storage: Memory  Maximum Storage: 2040kB
                           Buffers: shared hit=7760
 Planning:
   Buffers: shared hit=214
 Planning Time: 0.983 ms
 Execution Time: 54.957 ms
(53 rows)


[TEL] runs=[0.106, 0.089, 0.096, 0.064, 0.064] | median=0.089 ms
                                                QUERY PLAN                                                 
-----------------------------------------------------------------------------------------------------------
 Seq Scan on telefone  (cost=0.00..10.19 rows=300 width=19) (actual time=0.014..0.035 rows=300.00 loops=1)
   Filter: (tipo = 'celular'::tipo_telefone)
   Rows Removed by Filter: 195
   Buffers: shared hit=4
 Planning:
   Buffers: shared hit=69
 Planning Time: 0.158 ms
 Execution Time: 0.064 ms
(8 rows)
```

### 4.2 Depois da Criação dos Índices (`07_indices.sql`)

```text
[C5] runs=[2.734, 3.422, 3.084, 2.602, 2.99] | median=2.990 ms
                                                                                  QUERY PLAN                                                                                   
-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
 Incremental Sort  (cost=2670.53..3507.19 rows=190 width=104) (actual time=2.146..2.845 rows=225.00 loops=1)
   Sort Key: l.id_loja, p.preco DESC
   Presorted Key: l.id_loja
   Full-sort Groups: 7  Sort Method: quicksort  Average Memory: 28kB  Peak Memory: 28kB
   Buffers: shared hit=1633
   ->  Merge Join  (cost=2663.54..3501.09 rows=190 width=104) (actual time=1.999..2.742 rows=225.00 loops=1)
         Merge Cond: (p.id_loja = l.id_loja)
         Buffers: shared hit=1630
         ->  Sort  (cost=2656.19..2656.67 rows=190 width=51) (actual time=1.935..1.951 rows=225.00 loops=1)
               Sort Key: p.id_loja
               Sort Method: quicksort  Memory: 40kB
               Buffers: shared hit=1170
               ->  Seq Scan on produto p  (cost=0.00..2649.00 rows=190 width=51) (actual time=0.043..1.872 rows=225.00 loops=1)
                     Filter: (ativo AND (preco > (SubPlan 2)))
                     Rows Removed by Filter: 375
                     Buffers: shared hit=1170
                     SubPlan 2
                       ->  Aggregate  (cost=4.38..4.39 rows=1 width=32) (actual time=0.003..0.003 rows=1.00 loops=570)
                             Buffers: shared hit=1161
                             ->  Index Only Scan using idx_produto_loja_preco on produto p2_1  (cost=0.28..4.36 rows=5 width=6) (actual time=0.001..0.001 rows=5.00 loops=570)
                                   Index Cond: (id_loja = p.id_loja)
                                   Heap Fetches: 0
                                   Index Searches: 570
                                   Buffers: shared hit=1161
         ->  Sort  (cost=7.34..7.64 rows=120 width=29) (actual time=0.042..0.047 rows=120.00 loops=1)
               Sort Key: l.id_loja
               Sort Method: quicksort  Memory: 30kB
               Buffers: shared hit=2
               ->  Seq Scan on loja l  (cost=0.00..3.20 rows=120 width=29) (actual time=0.006..0.017 rows=120.00 loops=1)
                     Buffers: shared hit=2
         SubPlan 1
           ->  Aggregate  (cost=4.38..4.39 rows=1 width=32) (actual time=0.003..0.003 rows=1.00 loops=225)
                 Buffers: shared hit=458
                 ->  Index Only Scan using idx_produto_loja_preco on produto p2  (cost=0.28..4.36 rows=5 width=6) (actual time=0.001..0.001 rows=5.00 loops=225)
                       Index Cond: (id_loja = p.id_loja)
                       Heap Fetches: 0
                       Index Searches: 225
                       Buffers: shared hit=458
 Planning:
   Buffers: shared hit=221
 Planning Time: 0.875 ms
 Execution Time: 2.990 ms
(42 rows)

[C6] runs=[3.972, 5.099, 2.97, 4.786, 4.692] | median=4.692 ms
                                                                                    QUERY PLAN                                                                                    
----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
 Sort  (cost=758.30..758.45 rows=60 width=44) (actual time=4.593..4.598 rows=90.00 loops=1)
   Sort Key: l.id_loja
   Sort Method: quicksort  Memory: 30kB
   Buffers: shared hit=814
   ->  Nested Loop Anti Join  (cost=611.74..756.53 rows=60 width=44) (actual time=4.073..4.556 rows=90.00 loops=1)
         Join Filter: (NOT EXISTS(SubPlan 1))
         Rows Removed by Join Filter: 360
         Buffers: shared hit=811
         ->  Seq Scan on loja l  (cost=0.00..3.20 rows=120 width=44) (actual time=0.011..0.022 rows=120.00 loops=1)
               Buffers: shared hit=2
         ->  Materialize  (cost=611.74..611.80 rows=4 width=4) (actual time=0.034..0.034 rows=3.25 loops=120)
               Storage: Memory  Maximum Storage: 17kB
               Buffers: shared hit=28
               ->  HashAggregate  (cost=611.74..611.78 rows=4 width=4) (actual time=4.032..4.033 rows=4.00 loops=1)
                     Group Key: pedido.forma_pagamento
                     Batches: 1  Memory Usage: 32kB
                     Buffers: shared hit=28
                     ->  Index Only Scan using idx_pedido_concluido_loja_forma on pedido  (cost=0.29..540.39 rows=28540 width=4) (actual time=0.033..1.645 rows=28539.00 loops=1)
                           Heap Fetches: 7
                           Index Searches: 1
                           Buffers: shared hit=28
         SubPlan 1
           ->  Index Only Scan using idx_pedido_concluido_loja_forma on pedido p  (cost=0.29..9.87 rows=79 width=0) (actual time=0.001..0.001 rows=0.92 loops=390)
                 Index Cond: ((id_loja = l.id_loja) AND (forma_pagamento = pedido.forma_pagamento))
                 Heap Fetches: 0
                 Index Searches: 390
                 Buffers: shared hit=781
 Planning:
   Buffers: shared hit=171
 Planning Time: 0.693 ms
 Execution Time: 4.692 ms
(31 rows)


[C9] runs=[9.644, 12.597, 10.782, 12.328, 14.245] | median=12.328 ms
                                                                      QUERY PLAN                                                                       
-------------------------------------------------------------------------------------------------------------------------------------------------------
 GroupAggregate  (cost=0.57..2203.40 rows=4789 width=40) (actual time=14.190..14.191 rows=1.00 loops=1)
   Group Key: r.id_rota
   Filter: (count(e.id_entrega) < 2)
   Rows Removed by Filter: 14365
   Buffers: shared hit=631
   ->  Merge Left Join  (cost=0.57..1755.28 rows=51315 width=32) (actual time=0.020..10.252 rows=28731.00 loops=1)
         Merge Cond: (r.id_rota = e.id_rota)
         Buffers: shared hit=631
         ->  Index Scan using pk_rota on rota r  (cost=0.29..492.78 rows=14366 width=24) (actual time=0.006..1.627 rows=14366.00 loops=1)
               Index Searches: 1
               Buffers: shared hit=147
         ->  Index Scan using idx_entrega_rota on entrega e  (cost=0.29..1548.02 rows=51315 width=16) (actual time=0.010..3.797 rows=28732.00 loops=1)
               Index Searches: 1
               Buffers: shared hit=484
 Planning:
   Buffers: shared hit=204
 Planning Time: 0.691 ms
 Execution Time: 14.245 ms
(18 rows)


[C10] runs=[1.82, 1.893, 1.229, 1.251, 1.42] | median=1.420 ms
                                                                                     QUERY PLAN                                                                                      
-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
 Merge Join  (cost=698.81..703.97 rows=120 width=22) (actual time=1.233..1.291 rows=96.00 loops=1)
   Merge Cond: (p.id_pessoa = en.id_pessoa)
   Buffers: shared hit=115
   ->  Merge Join  (cost=692.47..702.37 rows=120 width=30) (actual time=1.189..1.226 rows=96.00 loops=1)
         Merge Cond: (p.id_pessoa = r.id_entregador)
         Buffers: shared hit=114
         ->  Index Scan using pk_pessoa on pessoa p  (cost=0.15..19.65 rows=300 width=22) (actual time=0.009..0.020 rows=97.00 loops=1)
               Index Searches: 1
               Buffers: shared hit=3
         ->  Sort  (cost=692.32..692.62 rows=120 width=8) (actual time=1.176..1.180 rows=96.00 loops=1)
               Sort Key: r.id_entregador
               Sort Method: quicksort  Memory: 25kB
               Buffers: shared hit=111
               ->  HashAggregate  (cost=686.98..688.18 rows=120 width=8) (actual time=1.153..1.159 rows=96.00 loops=1)
                     Group Key: r.id_entregador
                     Batches: 1  Memory Usage: 32kB
                     Buffers: shared hit=111
                     ->  Hash Join  (cost=328.20..686.55 rows=169 width=8) (actual time=0.191..1.134 rows=192.00 loops=1)
                           Hash Cond: (r.id_rota = e.id_rota)
                           Buffers: shared hit=111
                           ->  Seq Scan on rota r  (cost=0.00..249.66 rows=14366 width=16) (actual time=0.011..0.398 rows=14366.00 loops=1)
                                 Buffers: shared hit=106
                           ->  Hash  (cost=326.09..326.09 rows=169 width=8) (actual time=0.166..0.167 rows=192.00 loops=1)
                                 Buckets: 1024  Batches: 1  Memory Usage: 16kB
                                 Buffers: shared hit=5
                                 ->  Bitmap Heap Scan on entrega e  (cost=9.46..326.09 rows=169 width=8) (actual time=0.118..0.138 rows=192.00 loops=1)
                                       Recheck Cond: ((previsao_entrega < CURRENT_TIMESTAMP) AND (status = ANY ('{aceita,a_caminho}'::status_entrega[])))
                                       Heap Blocks: exact=4
                                       Buffers: shared hit=5
                                       ->  Bitmap Index Scan on idx_entrega_ativa_previsao_pedido  (cost=0.00..9.41 rows=169 width=0) (actual time=0.016..0.016 rows=192.00 loops=1)
                                             Index Cond: (previsao_entrega < CURRENT_TIMESTAMP)
                                             Index Searches: 1
                                             Buffers: shared hit=1
   ->  Sort  (cost=6.34..6.64 rows=120 width=8) (actual time=0.035..0.038 rows=96.00 loops=1)
         Sort Key: en.id_pessoa
         Sort Method: quicksort  Memory: 25kB
         Buffers: shared hit=1
         ->  Seq Scan on entregador en  (cost=0.00..2.20 rows=120 width=8) (actual time=0.015..0.019 rows=120.00 loops=1)
               Buffers: shared hit=1
 Planning:
   Buffers: shared hit=364
 Planning Time: 1.370 ms
 Execution Time: 1.420 ms
(43 rows)


[C11] runs=[61.139, 57.572, 64.414, 59.299, 66.079] | median=61.139 ms
                                                                                            QUERY PLAN                                                                                            
--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
 Gather Merge  (cost=23824.40..28819.50 rows=43828 width=32) (actual time=60.490..65.303 rows=28754.00 loops=1)
   Workers Planned: 1
   Workers Launched: 1
   Buffers: shared hit=11490
   ->  Sort  (cost=22824.39..22888.84 rows=25781 width=32) (actual time=58.419..59.113 rows=14377.00 loops=2)
         Sort Key: hp_aceito.data_hora DESC, p.id_pedido
         Sort Method: quicksort  Memory: 1073kB
         Buffers: shared hit=11490
         Worker 0:  Sort Method: quicksort  Memory: 1044kB
         ->  Parallel Hash Join  (cost=16181.35..20935.41 rows=25781 width=32) (actual time=41.130..55.847 rows=14377.00 loops=2)
               Hash Cond: (p.id_pedido = hp_aceito.id_pedido)
               Buffers: shared hit=11474
               ->  Parallel Seq Scan on pedido p  (cost=0.00..4205.47 rows=117647 width=24) (actual time=0.012..3.879 rows=100000.00 loops=2)
                     Buffers: shared hit=3029
               ->  Parallel Hash  (cost=15953.07..15953.07 rows=18262 width=16) (actual time=40.811..40.815 rows=14377.00 loops=2)
                     Buckets: 65536  Batches: 1  Memory Usage: 1888kB
                     Buffers: shared hit=8445
                     ->  Parallel Hash Anti Join  (cost=7908.80..15953.07 rows=18262 width=16) (actual time=19.100..38.635 rows=14377.00 loops=2)
                           Hash Cond: (hp_aceito.id_pedido = hp_pago.id_pedido)
                           Buffers: shared hit=8445
                           ->  Parallel Seq Scan on historico_pedido hp_aceito  (cost=0.00..7604.61 rows=60084 width=16) (actual time=0.943..11.386 rows=71407.00 loops=2)
                                 Filter: (status = 'aceito'::status_pedido)
                                 Rows Removed by Filter: 256972
                                 Buffers: shared hit=4184
                           ->  Parallel Hash  (cost=7331.86..7331.86 rows=46155 width=8) (actual time=17.647..17.648 rows=57030.00 loops=2)
                                 Buckets: 131072  Batches: 1  Memory Usage: 5504kB
                                 Buffers: shared hit=4261
                                 ->  Parallel Bitmap Heap Scan on historico_pedido hp_pago  (cost=2570.92..7331.86 rows=46155 width=8) (actual time=2.587..10.322 rows=57030.00 loops=2)
                                       Recheck Cond: (status = 'pago'::status_pedido)
                                       Heap Blocks: exact=2318
                                       Buffers: shared hit=4261
                                       Worker 0:  Heap Blocks: exact=1503
                                       ->  Bitmap Index Scan on idx_historico_pedido_status_data_hora  (cost=0.00..2543.22 rows=110773 width=0) (actual time=3.105..3.105 rows=114060.00 loops=1)
                                             Index Cond: (status = 'pago'::status_pedido)
                                             Index Searches: 1
                                             Buffers: shared hit=440
 Planning:
   Buffers: shared hit=235
 Planning Time: 1.092 ms
 Execution Time: 66.079 ms
(40 rows)


[C12] runs=[18.074, 13.87, 12.993, 15.953, 13.094] | median=13.870 ms
                                                                                  QUERY PLAN                                                                                  
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
 Sort  (cost=4048.67..4072.62 rows=9579 width=64) (actual time=12.795..12.922 rows=5745.00 loops=1)
   Sort Key: (round((EXTRACT(epoch FROM (he.data_hora - e.previsao_entrega)) / 60.0), 2)) DESC, e.id_entrega
   Sort Method: quicksort  Memory: 507kB
   Buffers: shared hit=708
   ->  Hash Join  (cost=2264.59..3415.23 rows=9579 width=64) (actual time=4.543..11.886 rows=5745.00 loops=1)
         Hash Cond: (e.id_entrega = he.id_entrega)
         Join Filter: (he.data_hora > e.previsao_entrega)
         Rows Removed by Join Filter: 22794
         Buffers: shared hit=702
         ->  Seq Scan on entrega e  (cost=0.00..920.15 rows=51315 width=24) (actual time=0.006..1.431 rows=51315.00 loops=1)
               Buffers: shared hit=407
         ->  Hash  (cost=1905.36..1905.36 rows=28738 width=16) (actual time=4.439..4.439 rows=28539.00 loops=1)
               Buckets: 32768  Batches: 1  Memory Usage: 1594kB
               Buffers: shared hit=295
               ->  Bitmap Heap Scan on historico_entrega he  (cost=671.14..1905.36 rows=28738 width=16) (actual time=0.734..2.246 rows=28539.00 loops=1)
                     Recheck Cond: (status = 'entregue'::status_entrega)
                     Heap Blocks: exact=183
                     Buffers: shared hit=295
                     ->  Bitmap Index Scan on idx_historico_entrega_status_data_hora  (cost=0.00..663.95 rows=28738 width=0) (actual time=0.710..0.710 rows=28539.00 loops=1)
                           Index Cond: (status = 'entregue'::status_entrega)
                           Index Searches: 1
                           Buffers: shared hit=112
 Planning:
   Buffers: shared hit=321
 Planning Time: 0.509 ms
 Execution Time: 13.094 ms
(26 rows)


[C13_CTE] runs=[56.835, 51.769, 48.311, 52.579, 54.167] | median=52.579 ms
                                                                                           QUERY PLAN                                                                                            
-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
 Sort  (cost=23997.38..24021.84 rows=9786 width=64) (actual time=52.809..53.718 rows=5745.00 loops=1)
   Sort Key: (round((dp.duracao_segundos / 60.0), 2)) DESC, dp.id_pedido
   Sort Method: quicksort  Memory: 507kB
   Buffers: shared hit=11153
   CTE duracoes_pedidos
     ->  Gather  (cost=10914.63..21897.90 rows=29358 width=64) (actual time=23.110..31.544 rows=28539.00 loops=1)
           Workers Planned: 2
           Workers Launched: 2
           Buffers: shared hit=11147
           ->  Parallel Hash Join  (cost=9914.63..17962.10 rows=12232 width=64) (actual time=20.369..32.520 rows=9513.00 loops=3)
                 Hash Cond: (hp_ini.id_pedido = p.id_pedido)
                 Buffers: shared hit=11147
                 ->  Parallel Seq Scan on historico_pedido hp_ini  (cost=0.00..7604.61 rows=82596 width=16) (actual time=0.013..7.323 rows=66666.67 loops=3)
                       Filter: (status = 'solicitado'::status_pedido)
                       Rows Removed by Filter: 152252
                       Buffers: shared hit=4184
                 ->  Parallel Hash  (cost=9696.83..9696.83 rows=17424 width=32) (actual time=18.381..18.385 rows=9513.00 loops=3)
                       Buckets: 32768  Batches: 1  Memory Usage: 2080kB
                       Buffers: shared hit=6963
                       ->  Parallel Hash Join  (cost=5182.53..9696.83 rows=17424 width=32) (actual time=6.758..16.531 rows=9513.00 loops=3)
                             Hash Cond: (p.id_pedido = hp_fim.id_pedido)
                             Buffers: shared hit=6963
                             ->  Parallel Seq Scan on pedido p  (cost=0.00..4205.47 rows=117647 width=16) (actual time=0.012..3.011 rows=66666.67 loops=3)
                                   Buffers: shared hit=3029
                             ->  Parallel Hash  (cost=5028.25..5028.25 rows=12342 width=16) (actual time=6.657..6.658 rows=9513.00 loops=3)
                                   Buckets: 32768  Batches: 1  Memory Usage: 1632kB
                                   Buffers: shared hit=3934
                                   ->  Parallel Bitmap Heap Scan on historico_pedido hp_fim  (cost=689.98..5028.25 rows=12342 width=16) (actual time=0.968..5.166 rows=9513.00 loops=3)
                                         Recheck Cond: (status = 'concluido'::status_pedido)
                                         Heap Blocks: exact=1210
                                         Buffers: shared hit=3934
                                         Worker 0:  Heap Blocks: exact=1162
                                         Worker 1:  Heap Blocks: exact=1449
                                         ->  Bitmap Index Scan on idx_historico_pedido_status_data_hora  (cost=0.00..682.57 rows=29620 width=0) (actual time=2.247..2.248 rows=28539.00 loops=1)
                                               Index Cond: (status = 'concluido'::status_pedido)
                                               Index Searches: 1
                                               Buffers: shared hit=113
   ->  Hash Join  (cost=736.20..1450.84 rows=9786 width=64) (actual time=39.806..47.595 rows=5745.00 loops=1)
         Hash Cond: (dp.id_loja = duracoes_pedidos.id_loja)
         Join Filter: (dp.duracao_segundos > (avg(duracoes_pedidos.duracao_segundos)))
         Rows Removed by Join Filter: 22794
         Buffers: shared hit=11147
         ->  CTE Scan on duracoes_pedidos dp  (cost=0.00..587.16 rows=29358 width=64) (actual time=23.113..24.768 rows=28539.00 loops=1)
               Storage: Memory  Maximum Storage: 2040kB
               Buffers: shared hit=2198
         ->  Hash  (cost=735.07..735.07 rows=90 width=40) (actual time=16.669..16.670 rows=90.00 loops=1)
               Buckets: 1024  Batches: 1  Memory Usage: 13kB
               Buffers: shared hit=8949
               ->  HashAggregate  (cost=733.95..735.07 rows=90 width=40) (actual time=16.626..16.654 rows=90.00 loops=1)
                     Group Key: duracoes_pedidos.id_loja
                     Batches: 1  Memory Usage: 56kB
                     Buffers: shared hit=8949
                     ->  CTE Scan on duracoes_pedidos  (cost=0.00..587.16 rows=29358 width=40) (actual time=0.001..11.609 rows=28539.00 loops=1)
                           Storage: Memory  Maximum Storage: 2040kB
                           Buffers: shared hit=8949
 Planning:
   Buffers: shared hit=269
 Planning Time: 1.074 ms
 Execution Time: 54.167 ms
(59 rows)


[TEL] runs=[0.103, 0.097, 0.096, 0.107, 0.1] | median=0.100 ms
                                                QUERY PLAN                                                 
-----------------------------------------------------------------------------------------------------------
 Seq Scan on telefone  (cost=0.00..10.19 rows=300 width=19) (actual time=0.021..0.057 rows=300.00 loops=1)
   Filter: (tipo = 'celular'::tipo_telefone)
   Rows Removed by Filter: 195
   Buffers: shared hit=4
 Planning:
   Buffers: shared hit=91
 Planning Time: 0.364 ms
 Execution Time: 0.100 ms
(8 rows)
```
