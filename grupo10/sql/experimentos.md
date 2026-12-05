# E6 — Experimentos e Leitura do Plano de Execução (Seção 8.2)

## 1. Objetivo e Ambiente de Reprodução

Avaliar o impacto dos índices secundários definidos em `07_indices.sql` (e da reescrita com CTE na Consulta 13) sobre a **base oficial consolidada da E4** (`01_esquema.sql` + `02_carga.sql`) no **PostgreSQL 18** (Docker), comparando os planos de execução via `EXPLAIN (ANALYZE, BUFFERS)` **antes** e **depois** da criação dos índices e após `ANALYZE`.

- **Volume da base oficial (`02_carga.sql`):**
  - `historico_pedido`: **656.757** linhas
  - `pedido`: **200.000** linhas
  - `historico_entrega`: **137.220** linhas
  - `entrega`: **51.315** linhas
  - `rota`: **14.366** linhas
  - `telefone`: **495** linhas
  - `pessoa`: **300** linhas

---

## 2. Resumo Comparativo (Base Oficial E4)

| Consulta | Linhas na tabela | Tempo sem índice | Tempo com índice | Operação antes | Operação depois |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Consulta 6 (lojas com pedidos concluídos em todas as formas de pagamento — Comércio e Finanças) | `pedido`: 200.000 | 24,917 ms | 11,087 ms | `Parallel Seq Scan` + `Seq Scan` em `pedido` | `Bitmap Index Scan` + `Index Only Scan` (`idx_pedido_concluido_loja_forma`) em `pedido` |
| Consulta 9 (rotas com menos de duas entregas vinculadas — Logística) | `entrega`: 51.315 / `rota`: 14.366 | 11,563 ms | 9,395 ms | `Hash Right Join` (`Seq Scan` em `entrega` e `rota`) | `Merge Left Join` (`Index Scan` via `pk_rota` e `idx_entrega_rota`) |
| Consulta 10 (entregadores com entregas ativas atrasadas — Logística) | `entrega`: 51.315 / `rota`: 14.366 | 3,311 ms | 1,087 ms | `Seq Scan` em `entrega` | `Bitmap Index Scan` (`idx_entrega_ativa_previsao_pedido`) + `Bitmap Heap Scan` em `entrega` |
| Consulta 11 (pedidos aceitos sem registro de pagamento — Auditoria) | `historico_pedido`: 656.757 | 67,021 ms | 65,458 ms | `Parallel Seq Scan` em `historico_pedido` (`hp_aceito` e `hp_pago`) | `Bitmap Index Scan` (`idx_historico_pedido_status_data_hora`) + `Parallel Bitmap Heap Scan` em `hp_pago` |
| Consulta 12 (entregas concluídas após a previsão — Auditoria) | `historico_entrega`: 137.220 / `entrega`: 51.315 | 21,554 ms | 14,444 ms | `Seq Scan` em `historico_entrega` | `Bitmap Index Scan` (`idx_historico_entrega_status_data_hora`) + `Bitmap Heap Scan` em `historico_entrega` |
| Consulta 13 (pedidos concluídos acima do tempo médio da loja — Auditoria, pós-reescrita com CTE) | `historico_pedido`: 656.757 / `pedido`: 200.000 | > 5 min (subconsulta correlacionada) / 59,523 ms (CTE) | 52,080 ms (CTE + índice) | `SubPlan 1` correlacionado (`Parallel Seq Scan` repetido por pedido) / `Parallel Seq Scan` em `hp_fim` na CTE | `Bitmap Index Scan` (`idx_historico_pedido_status_data_hora`) + `Parallel Bitmap Heap Scan` em `hp_fim` na CTE |
| Consulta de teste — índice não utilizado (`telefone` por `tipo = 'celular'` — Identidade) | `telefone`: 495 | 0,294 ms | 0,071 ms | `Seq Scan` em `telefone` | `Seq Scan` em `telefone` (`idx_telefone_tipo` ignorado) |

---

## 3. Análise dos Planos de Execução

### 3.1 Consulta 6 — Lojas com pedidos concluídos em todas as formas de pagamento (Comércio e Finanças)

- **Índice envolvido:** `idx_pedido_concluido_loja_forma` (B-tree parcial em `pedido(id_loja, forma_pagamento) WHERE status = 'concluido'`).
- **O que mudou no plano:**
  - **Antes:** `Parallel Seq Scan on pedido` (com `HashAggregate` para listar as formas distintas) e `Seq Scan on pedido p` (materializado via `hashed SubPlan 2` sobre todas as 200.000 linhas filtrando `status = 'concluido'`). Custo total estimado: `5542.76..32645.84`, tempo real: `24,917 ms`.
  - **Depois:** O levantamento de formas usa `Bitmap Index Scan on idx_pedido_concluido_loja_forma` (apenas as 28.539 linhas concluídas) e o anti-join interno passa a usar `Index Only Scan using idx_pedido_concluido_loja_forma on pedido p` com `Index Cond: ((id_loja = l.id_loja) AND (forma_pagamento = pedido.forma_pagamento))`. Custo total estimado: `3730.35..5196.65`, tempo real: `11,087 ms`.
- **Custo estimado vs. tempo real:** O custo estimado caiu **~84,1%** (de `32.645,84` para `5.196,65`) e o tempo real caiu **~55,5%** (de `24,917 ms` para `11,087 ms` — cerca de **2,25x** mais rápido). O ganho em tempo real é menor que a redução de custo estimado porque a parte externa (`HashAggregate` das formas) ainda visita as páginas do heap onde estão os pedidos concluídos (`Heap Blocks: exact=3029`), mas a eliminação dos `Seq Scan` torna o plano escalável conforme cresce a proporção de pedidos em outros status.

```text
-- ANTES:
Nested Loop Anti Join  (cost=5542.76..32645.84 rows=60 width=44) (actual time=24.769..24.890 rows=90.00 loops=1)
  ...
  -> Parallel Seq Scan on pedido  (cost=0.00..4499.59 rows=17176 width=4) (actual time=0.100..7.929 rows=14269.50 loops=2)
  SubPlan 2
    -> Seq Scan on pedido p  (cost=0.00..5529.00 rows=29200 width=12) (actual time=0.009..10.966 rows=28539.00 loops=1)
Execution Time: 24.917 ms

-- DEPOIS:
Nested Loop Anti Join  (cost=3730.35..5196.65 rows=60 width=44) (actual time=10.633..11.033 rows=90.00 loops=1)
  ...
  -> Bitmap Index Scan on idx_pedido_concluido_loja_forma  (cost=0.00..254.69 rows=29280 width=0) (actual time=1.266..1.266 rows=28539.00 loops=1)
  SubPlan 1
    -> Index Only Scan using idx_pedido_concluido_loja_forma on pedido p  (cost=0.29..325.89 rows=81 width=0) (actual time=0.001..0.001 rows=0.92 loops=390)
Execution Time: 11.087 ms
```

---

### 3.2 Consulta 9 — Rotas com menos de duas entregas vinculadas (Logística)

- **Índice envolvido:** `idx_entrega_rota` (B-tree em `entrega(id_rota)`).
- **O que mudou no plano:**
  - **Antes:** `HashAggregate` alimentado por `Hash Right Join`, exigindo `Seq Scan on entrega e` (51.315 linhas) e `Seq Scan on rota r` (14.366 linhas), além da construção de tabela hash em memória (`913 kB` para `rota` e `1.561 kB` no `HashAggregate`). Custo total estimado: `2224.97..2236.94`, tempo real: `11,563 ms`.
  - **Depois:** O otimizador substitui a junção hash por `GroupAggregate` + `Merge Left Join`, percorrendo `pk_rota` e `idx_entrega_rota` já ordenados por `id_rota`, eliminando a ordenação final (`Sort`) e o hash em memória. Custo total estimado: `0.57..2198.75`, tempo real: `9,395 ms`.
- **Custo estimado vs. tempo real:** A redução de custo total estimado é modesta (~1,7%, porque a consulta ainda agrega todas as 14.366 rotas), mas o tempo real caiu **~18,8%** (`11,563 ms` para `9,395 ms`) e o custo de inicialização despencou de `2224.97` para `0.57`, eliminando estruturas hash intermediárias. Além do efeito na Consulta 9, `idx_entrega_rota` evita varredura sequencial na verificação do gatilho de capacidade máxima da rota.

---

### 3.3 Consulta 10 — Entregadores com entregas ativas atrasadas (Logística)

- **Índice envolvido:** `idx_entrega_ativa_previsao_pedido` (B-tree parcial em `entrega(previsao_entrega, id_pedido) WHERE status IN ('aceita', 'a_caminho')`).
- **O que mudou no plano:**
  - **Antes:** `Seq Scan on entrega e` (`cost=0.00..1305.01`, `actual time=0.003..2.238 ms`, `Buffers: shared hit=407`), descartando 51.123 das 51.315 linhas para aproveitar apenas 192 entregas atrasadas. Custo total: `1678.07..1683.23`, tempo real: `3,311 ms`.
  - **Depois:** `Bitmap Index Scan on idx_entrega_ativa_previsao_pedido` (`cost=0.00..9.52`, `actual time=0.012..0.012 ms`, 1 página lida) + `Bitmap Heap Scan on entrega e` (`cost=9.57..339.58`, `Heap Blocks: exact=4`, apenas 5 páginas de buffer no total para ler as 192 linhas). Custo total: `712.59..717.75`, tempo real: `1,087 ms`.
- **Custo estimado vs. tempo real:** O custo estimado total caiu **~57,4%** (`1.683,23` para `717,75`) e o tempo real caiu **~67,2%** (`3,311 ms` para `1,087 ms`, **~3,0x** mais rápido), pois o índice parcial reduz o conjunto indexado exclusivamente aos estados `'aceita'` e `'a_caminho'`.

---

### 3.4 Consultas 11 e 12 — Trilha Cronológica e SLA de Entregas (Auditoria)

- **Índices envolvidos:** `idx_historico_pedido_status_data_hora` em `historico_pedido(status, data_hora)` e `idx_historico_entrega_status_data_hora` em `historico_entrega(status, data_hora)`.
- **O que mudou no plano:**
  - **Consulta 11 (`historico_pedido`: 656.757 linhas):** antes executava `Parallel Seq Scan` em `historico_pedido` para os dois lados do `Parallel Hash Anti Join` (`hp_aceito` com 142.814 linhas e `hp_pago` com 114.060 linhas), custando `29.262,29` estimados e `67,021 ms` reais. Com `idx_historico_pedido_status_data_hora`, o filtro seletivo de `hp_pago` (`status = 'pago'`) passou para `Bitmap Index Scan` (`440` páginas do índice) + `Parallel Bitmap Heap Scan` (`cost=23967.19..29142.59`, `65,458 ms`).
  - **Consulta 12 (`historico_entrega`: 137.220 linhas):** antes executava `Seq Scan on historico_entrega he` (`cost=0.00..2590.25`, `Buffers: shared hit=6 read=869`) descartando 108.681 linhas (`21,554 ms` no total). Com `idx_historico_entrega_status_data_hora`, mudou para `Bitmap Index Scan` + `Bitmap Heap Scan` (`cost=665.30..1896.57`, `Heap Blocks: exact=183`, `Buffers: shared hit=183 read=112`), reduzindo o tempo total para `14,444 ms`.
- **Custo estimado vs. tempo real:** Na Consulta 12, a redução do tempo real foi de **~33,0%** (`21,554 ms` para `14,444 ms`) com queda de `875` para `295` blocos lidos em `historico_entrega`. Na Consulta 11, a melhoria de tempo real foi discreta (**~2,3%**, `67,021 ms` para `65,458 ms`), pois `status = 'pago'` corresponde a ~17,4% da tabela (`114.060` de `656.757` linhas) e já se beneficia de leitura paralela; nesse cenário, o otimizador escolhe `Bitmap Index Scan` em vez de `Index Scan` puro para evitar I/O aleatório no heap.

---

### 3.5 Consulta 13 — Caso da E5: Subconsulta Correlacionada vs. CTE e Índice (Auditoria)

Este experimento documenta a otimização aplicada após a devolutiva da E5 sobre a Consulta 13 (*pedidos concluídos com duração total entre `'solicitado'` e `'concluido'` acima da média da respectiva loja*), envolvendo `historico_pedido` (**656.757 linhas**) e `pedido` (**200.000 linhas**).

1. **Plano original (subconsulta correlacionada no `WHERE`, sem índices secundários):**
   - O `EXPLAIN` (sem execução completa, pois excedeu **5 minutos** no PostgreSQL 16 durante a avaliação da E5 e foi cancelado por timeout) mostra que o otimizador gerava um `Join Filter` chamando `SubPlan 1` sobre cada pedido concluído:
     ```text
     -> Hash Join  (cost=17255.18..30107.57 rows=9376 width=64)
          Join Filter: (EXTRACT(epoch FROM (hp_fim.data_hora - hp_ini.data_hora)) > (SubPlan 1))
          ...
          SubPlan 1
            -> Aggregate  (cost=14984.06..14984.07 rows=1 width=32)
                 -> Nested Loop  (cost=4043.63..14981.72 rows=312 width=16)
                      -> Hash Join ...
                           -> Parallel Seq Scan on historico_pedido hp2_fim  (cost=0.00..7604.61 rows=11566 width=16)
                           -> Bitmap Heap Scan on pedido p2 (uq_pedido_loja)
     ```
   - Apesar de o custo total exibido no cabeçalho ser enganoso (`30107.57` no plano estimado pelo PostgreSQL quando não materializa todas as execuções do `SubPlan`), cada invocação de `SubPlan 1` possui custo estimado de **`14.984,07`** e executa um `Parallel Seq Scan` na tabela inteira de `historico_pedido` (656.757 linhas), repetido **28.539 vezes** — explicando o travamento acima de 5 minutos. Mesmo criando `idx_historico_pedido_status_data_hora` sem reescrever a consulta, o `SubPlan 1` ainda manteria custo **`8.805,34`** por linha.

2. **Reescrita com CTE `duracoes_pedidos` + subconsulta agregada no `FROM` (sem índices secundários):**
   - Ao isolar o cálculo de `(id_pedido, id_loja, duracao_segundos)` em uma CTE calculada **uma única vez** (`28.539` linhas em memória, `2.040 kB`) e calcular a média por loja via `HashAggregate` + `Hash Join`, o `SubPlan` correlacionado desaparece completamente:
   - Custo total estimado: `26337.76..26361.20` | Tempo real: **`59,523 ms`** (de mais de 5 minutos para menos de 60 ms, retornando **5.745 linhas**).

3. **Reescrita com CTE + índice `idx_historico_pedido_status_data_hora`:**
   - Com o índice em `historico_pedido(status, data_hora)`, a leitura de `hp_fim` (`status = 'concluido'`, 28.539 linhas — apenas ~4,3% de `historico_pedido`) deixa de ser `Parallel Seq Scan` (`cost=0.00..7604.61`) e passa a usar **`Bitmap Index Scan on idx_historico_pedido_status_data_hora`** + **`Parallel Bitmap Heap Scan`** (`cost=659.80..4991.22`), reduzindo o custo total estimado da consulta para `23837.76..23861.69` e o tempo real de execução para **`52,080 ms`** (-12,5% adicionais sobre a CTE sem índice).

```text
-- DEPOIS (CTE duracoes_pedidos + idx_historico_pedido_status_data_hora):
Sort  (cost=23837.76..23861.69 rows=9574 width=64) (actual time=51.401..51.923 rows=5745.00 loops=1)
  CTE duracoes_pedidos
    -> Gather  (cost=10861.09..21785.23 rows=28722 width=64) (actual time=23.679..36.965 rows=28539.00 loops=1)
         -> Parallel Hash Join ...
              -> Parallel Seq Scan on historico_pedido hp_ini (status = 'solicitado')
              -> Parallel Hash Join ...
                   -> Parallel Seq Scan on pedido p
                   -> Parallel Bitmap Heap Scan on historico_pedido hp_fim  (cost=659.80..4991.22 rows=11794 width=16)
                        -> Bitmap Index Scan on idx_historico_pedido_status_data_hora (status = 'concluido')
  -> Hash Join  (Hash Cond: dp.id_loja = duracoes_pedidos.id_loja)
Execution Time: 52.080 ms
```

---

### 3.6 Caso em que o índice criado NÃO é utilizado (Identidade e Contato)

- **Consulta medida:**
  ```sql
  SELECT id_pessoa, numero
    FROM telefone
   WHERE tipo = 'celular';
  ```
- **Índice existente:** `idx_telefone_tipo` em `telefone USING btree (tipo)`.
- **Comportamento observado:** Tanto antes quanto depois da criação do índice, o otimizador escolheu **`Seq Scan on telefone`** (custo estimado `0.00..10.19`, tempo real `0,294 ms` antes com 4 páginas lidas do disco e `0,071 ms` depois em cache hit — variação decorrente apenas de cache de buffer), ignorando completamente `idx_telefone_tipo`.
- **Justificativa técnica:** A coluna `tipo` possui baixa cardinalidade (apenas 3 valores possíveis), e `'celular'` corresponde a **300 das 495 linhas** (**~60,6%** da tabela). Como a tabela inteira cabe em apenas **4 páginas** de 8 kB (`Buffers: shared hit=4`), percorrer a árvore B do índice para em seguida visitar aleatoriamente praticamente todas as páginas do heap teria custo superior ao de uma única leitura sequencial (`Seq Scan`). Apoiado nas estatísticas do `ANALYZE`, o otimizador descarta `idx_telefone_tipo`.
