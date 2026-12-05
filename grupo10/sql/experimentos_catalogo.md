# Experimentos de Desempenho e Índices — Subdomínio Catálogo

Este documento registra os experimentos de otimização de consultas para o **Subdomínio Catálogo** com os índices definidos em [07_indices_catalogo.sql](./07_indices_catalogo.sql) sobre o esquema de [catalogo_postgresql14.sql](./catalogo_postgresql14.sql), utilizando as consultas de [04_consultas_catalogo.sql](./04_consultas_catalogo.sql) e a visão `vw_produtos_ativos` de [05_visoes_catalogo.sql](./05_visoes_catalogo.sql).

---

## 1. Ambiente e Massa de Dados dos Testes

- **SGBD:** PostgreSQL 16 (`postgres:16-alpine` em container Docker).
- **Esquema base:** [catalogo_postgresql14.sql](./catalogo_postgresql14.sql) + carga inicial [02_carga_catalogo_download.sql](./02_carga_catalogo_download.sql).
- **Massa de dados sintética para avaliação de planos:** como a carga inicial possui apenas 150 produtos e 3 lojas (cenário em que tabelas pequenas cabem em poucas páginas e o otimizador tende a preferir `Seq Scan`), o banco de testes foi expandido com dados sintéticos mantendo a mesma distribuição estrutural do subdomínio Catálogo:
  - `Loja`: **500** registros
  - `Categoria`: **5.003** registros
  - `Produto`: **50.150** registros (~10% com `ativo = FALSE`)
  - `Produto_Categoria`: **100.180** associações
- **Estatísticas e visibilidade:** executado `VACUUM ANALYZE` antes da coleta de cada bateria (`antes` e `depois` dos índices), garantindo estatísticas atualizadas no catálogo do PostgreSQL e *Visibility Map* limpo para `Index Only Scan`.
- **Comando utilizado:** `EXPLAIN (ANALYZE, BUFFERS)`.

---

## 2. Experimento 1 — Consulta Extra 9 (`GROUP BY` + `HAVING`)

**Consulta avaliada** ([04_consultas_catalogo.sql](./04_consultas_catalogo.sql#L85-L97)):

```sql
SELECT
    l.id_loja,
    l.nome,
    COUNT(DISTINCT pc.id_categoria) AS quantidade_categorias
FROM Loja AS l
INNER JOIN Produto_Categoria AS pc
    ON pc.id_loja = l.id_loja
GROUP BY
    l.id_loja,
    l.nome
HAVING COUNT(DISTINCT pc.id_categoria) >= 2
ORDER BY
    l.id_loja;
```

**Índice relevante criado:** `idx_produto_categoria_loja_cat ON Produto_Categoria (id_loja, id_categoria, id_produto)`.

### 2.1 Plano ANTES do índice

```text
GroupAggregate  (cost=12300.82..13058.42 rows=167 width=24) (actual time=162.688..220.787 rows=500 loops=1)
  Group Key: l.id_loja
  Filter: (count(DISTINCT pc.id_categoria) >= 2)
  Buffers: shared hit=650, temp read=497 written=498
  ->  Sort  (cost=12300.82..12551.27 rows=100180 width=24) (actual time=162.513..196.105 rows=100180 loops=1)
        Sort Key: l.id_loja, pc.id_categoria
        Sort Method: external merge  Disk: 3976kB
        Buffers: shared hit=650, temp read=497 written=498
        ->  Hash Join  (cost=19.25..1925.25 rows=100180 width=24) (actual time=0.501..61.588 rows=100180 loops=1)
              Hash Cond: (pc.id_loja = l.id_loja)
              Buffers: shared hit=647
              ->  Seq Scan on produto_categoria pc  (cost=0.00..1640.80 rows=100180 width=16) (actual time=0.012..14.619 rows=100180 loops=1)
                    Buffers: shared hit=639
              ->  Hash  (cost=13.00..13.00 rows=500 width=16) (actual time=0.434..0.436 rows=500 loops=1)
                    Buckets: 1024  Batches: 1  Memory Usage: 32kB
                    Buffers: shared hit=8
                    ->  Seq Scan on loja l  (cost=0.00..13.00 rows=500 width=16) (actual time=0.014..0.187 rows=500 loops=1)
                          Buffers: shared hit=8
Planning Time: 3.400 ms
Execution Time: 222.875 ms
```

### 2.2 Plano DEPOIS do índice

```text
GroupAggregate  (cost=0.69..5298.54 rows=167 width=24) (actual time=0.398..81.369 rows=500 loops=1)
  Group Key: l.id_loja
  Filter: (count(DISTINCT pc.id_categoria) >= 2)
  Buffers: shared hit=15 read=493
  ->  Merge Join  (cost=0.69..4791.39 rows=100180 width=24) (actual time=0.165..63.374 rows=100180 loops=1)
        Merge Cond: (pc.id_loja = l.id_loja)
        Buffers: shared hit=15 read=493
        ->  Index Only Scan using idx_produto_categoria_loja_cat on produto_categoria pc  (cost=0.42..3503.12 rows=100180 width=16) (actual time=0.118..34.914 rows=100180 loops=1)
              Heap Fetches: 0
              Buffers: shared hit=4 read=493
        ->  Index Scan using pk_loja on loja l  (cost=0.27..34.77 rows=500 width=16) (actual time=0.037..0.340 rows=500 loops=1)
              Buffers: shared hit=11
Planning Time: 0.737 ms
Execution Time: 81.663 ms
```

### 2.3 Análise da mudança no plano e custo vs. tempo real

| Métrica | Antes | Depois | Variação |
| :--- | ---: | ---: | ---: |
| **Custo estimado total** | `13058.42` | `5298.54` | **-59,4%** |
| **Tempo real de execução** | `222.875 ms` | `81.663 ms` | **-63,4%** (~2,7x mais rápido) |
| **I/O temporário em disco** | `3976 kB` (`temp read=497 written=498`) | `0 kB` | **Eliminado** |

- **O que mudou no plano:** o otimizador substituiu `Seq Scan on produto_categoria` + `Seq Scan on loja` + `Hash Join` + `Sort (external merge Disk: 3976kB)` por **`Index Only Scan using idx_produto_categoria_loja_cat`** + **`Index Scan using pk_loja`** + **`Merge Join`**. Como o índice já entrega os registros ordenados por `(id_loja, id_categoria)`, o nó `Sort` (que derramava para disco) foi completamente eliminado.
- **Relação custo estimado vs. tempo real:** a redução do custo estimado (~59,4%) acompanhou de perto a redução do tempo real (~63,4%), pois o modelo de custo do PostgreSQL penaliza fortemente a ordenação de 100 mil linhas com *spill* em disco (`Sort` respondia por ~80% do custo estimado inicial).

---

## 3. Experimento 2 — Consulta Extra 10 (Subconsulta Correlacionada)

**Consulta avaliada** ([04_consultas_catalogo.sql](./04_consultas_catalogo.sql#L115-L137)):

```sql
SELECT
    l.id_loja,
    l.nome AS nome_loja,
    p.id_produto,
    p.nome AS nome_produto,
    p.preco,
    (
        SELECT AVG(p2.preco)
        FROM Produto AS p2
        WHERE p2.id_loja = p.id_loja
    ) AS media_preco_loja
FROM Produto AS p
INNER JOIN Loja AS l
    ON l.id_loja = p.id_loja
WHERE p.ativo = TRUE
  AND p.preco > (
      SELECT AVG(p2.preco)
      FROM Produto AS p2
      WHERE p2.id_loja = p.id_loja
  )
ORDER BY
    l.id_loja,
    p.preco DESC;
```

**Índices relevantes criados:**
- `idx_produto_ativos_loja_preco ON Produto (id_loja, preco) INCLUDE (id_produto, nome) WHERE ativo = TRUE`
- `idx_produto_loja_preco ON Produto (id_loja, preco) INCLUDE (ativo, nome)`

### 3.1 Plano ANTES dos índices

```text
Incremental Sort  (cost=36029.59..18014714.57 rows=15045 width=75) (actual time=860.560..9473.356 rows=22547 loops=1)
  Sort Key: l.id_loja, p.preco DESC
  Presorted Key: l.id_loja
  Buffers: shared hit=6968565
  ->  Nested Loop  (cost=0.56..18014147.06 rows=15045 width=75) (actual time=822.597..9419.550 rows=22547 loops=1)
        ->  Index Scan using pk_loja on loja l  (cost=0.27..34.77 rows=500 width=16) (actual time=0.053..0.645 rows=500 loops=1)
        ->  Index Scan using uk_produto_loja_produto on produto p  (cost=0.29..27696.86 rows=30 width=35) (actual time=0.310..11.489 rows=45 loops=500)
              Index Cond: (id_loja = l.id_loja)
              Filter: (ativo AND (preco > (SubPlan 2)))
              Rows Removed by Filter: 55
              SubPlan 2
                ->  Aggregate  (cost=276.86..276.87 rows=1 width=32) (actual time=0.125..0.125 rows=1 loops=45135)
                      ->  Bitmap Heap Scan on produto p2_1  (cost=5.07..276.61 rows=100 width=6) (actual time=0.018..0.100 rows=100 loops=45135)
                            Recheck Cond: (id_loja = p.id_loja)
                            ->  Bitmap Index Scan on uk_produto_loja_produto  (cost=0.00..5.04 rows=100 width=0) (actual time=0.009..0.009 rows=100 loops=45135)
                                  Index Cond: (id_loja = p.id_loja)
        SubPlan 1
          ->  Aggregate  (cost=276.86..276.87 rows=1 width=32) (actual time=0.126..0.126 rows=1 loops=22547)
                ->  Bitmap Heap Scan on produto p2  (cost=5.07..276.61 rows=100 width=6) (actual time=0.018..0.100 rows=100 loops=22547)
                      Recheck Cond: (id_loja = p.id_loja)
                      ->  Bitmap Index Scan on uk_produto_loja_produto  (cost=0.00..5.04 rows=100 width=0) (actual time=0.009..0.009 rows=100 loops=22547)
                            Index Cond: (id_loja = p.id_loja)
Planning Time: 1.903 ms
Execution Time: 10242.928 ms
```

### 3.2 Plano DEPOIS dos índices

```text
Incremental Sort  (cost=777.97..388837.94 rows=15030 width=75) (actual time=182.733..3968.918 rows=22547 loops=1)
  Sort Key: l.id_loja, p.preco DESC
  Presorted Key: l.id_loja
  Buffers: shared hit=244666 read=624
  ->  Nested Loop  (cost=0.69..388271.10 rows=15030 width=75) (actual time=163.878..3897.444 rows=22547 loops=1)
        ->  Index Scan using pk_loja on loja l  (cost=0.27..34.77 rows=500 width=16) (actual time=0.056..0.786 rows=500 loops=1)
        ->  Index Only Scan using idx_produto_ativos_loja_preco on produto p  (cost=0.41..582.96 rows=30 width=35) (actual time=2.570..5.017 rows=45 loops=500)
              Index Cond: (id_loja = l.id_loja)
              Filter: (preco > (SubPlan 2))
              Rows Removed by Filter: 45
              Heap Fetches: 0
              SubPlan 2
                ->  Aggregate  (cost=6.42..6.43 rows=1 width=32) (actual time=0.054..0.054 rows=1 loops=45135)
                      ->  Index Only Scan using idx_produto_loja_preco on produto p2_1  (cost=0.41..6.17 rows=100 width=6) (actual time=0.007..0.030 rows=100 loops=45135)
                            Index Cond: (id_loja = p.id_loja)
                            Heap Fetches: 0
        SubPlan 1
          ->  Aggregate  (cost=6.42..6.43 rows=1 width=32) (actual time=0.053..0.053 rows=1 loops=22547)
                ->  Index Only Scan using idx_produto_loja_preco on produto p2  (cost=0.41..6.17 rows=100 width=6) (actual time=0.007..0.030 rows=100 loops=22547)
                      Index Cond: (id_loja = p.id_loja)
                      Heap Fetches: 0
Planning Time: 2.314 ms
Execution Time: 4019.507 ms
```

### 3.3 Análise da mudança no plano e custo vs. tempo real

| Métrica | Antes | Depois | Variação |
| :--- | ---: | ---: | ---: |
| **Custo estimado total** | `18014714.57` | `388837.94` | **-97,8%** (~46x menor) |
| **Tempo real de execução** | `10242.928 ms` | `4019.507 ms` | **-60,8%** (~2,5x mais rápido) |
| **Buffers lidos (`shared`)** | `6.968.565` | `245.290` | **-96,5%** (~28x menos páginas) |

- **O que mudou no plano:**
  1. Na consulta externa, `Index Scan using uk_produto_loja_produto` foi substituído por **`Index Only Scan using idx_produto_ativos_loja_preco`** (`Heap Fetches: 0`), evitando ler produtos inativos e acessos ao heap da tabela.
  2. Nos dois `SubPlan`s da subconsulta correlacionada (`45.135` + `22.547` = `67.682` execuções), `Bitmap Index Scan` + `Bitmap Heap Scan` sobre `uk_produto_loja_produto` foi substituído por **`Index Only Scan using idx_produto_loja_preco`** (`Heap Fetches: 0`), pois a coluna `preco` passou a estar diretamente no índice.
- **Relação custo estimado vs. tempo real:** o custo estimado caiu **46x** (proporcional à queda de **28x** nos buffers lidos), enquanto o tempo real caiu **2,5x**. Essa diferença ocorre porque, na execução real com os dados em cache (`shared hit`), o custo fixo de CPU por invocação de `SubPlan` + agregação (`67.682` loops × ~`0,05 ms`) passa a dominar o tempo de execução quando o I/O de páginas de heap é eliminado.

---

## 4. Experimento 3 — Catálogo Ativo por Loja e Faixa de Preço

**Consulta avaliada** (filtro comum sobre `vw_produtos_ativos` de [05_visoes_catalogo.sql](./05_visoes_catalogo.sql#L47-L57)):

```sql
SELECT id_produto, nome, preco
FROM Produto
WHERE id_loja = 42
  AND ativo = TRUE
  AND preco BETWEEN 10.00 AND 30.00
ORDER BY preco;
```

- **Antes:** `Bitmap Index Scan on uk_produto_loja_produto` + `Bitmap Heap Scan` (`Rows Removed by Filter: 92`, `shared hit=103`) + `Sort` — `cost=277.23..277.25`, **`0.375 ms`**.
- **Depois:** **`Index Only Scan using idx_produto_ativos_loja_preco`** (`Heap Fetches: 0`, `shared hit=4`) — `cost=0.41..4.62`, **`0.102 ms`**.
- **Mudança no plano:** além de substituir o `Bitmap Heap Scan` por `Index Only Scan`, o índice parcial já armazena os produtos ativos ordenados por `(id_loja, preco)`, eliminando tanto o filtro em memória (`Rows Removed by Filter`) quanto o operador `Sort`.

---

## 5. Caso em que o Índice Criado NÃO é Usado — Consulta 5 Completa

**Consulta avaliada** ([04_consultas_catalogo.sql](./04_consultas_catalogo.sql#L30-L43)):

```sql
SELECT
    p.nome AS nome_produto,
    p.preco,
    c.nome AS nome_categoria
FROM Produto AS p
INNER JOIN Produto_Categoria AS pc
    ON pc.id_loja = p.id_loja
   AND pc.id_produto = p.id_produto
INNER JOIN Categoria AS c
    ON c.id_loja = pc.id_loja
   AND c.id_categoria = pc.id_categoria
ORDER BY
    p.nome,
    c.nome;
```

**Índices disponíveis não utilizados nesta consulta:** `idx_produto_nome ON Produto (nome)` e `idx_produto_categoria_loja_prod ON Produto_Categoria (id_loja, id_produto, id_categoria)`.

### 5.1 Plano observado (idêntico ANTES e DEPOIS dos índices)

```text
Sort  (cost=15496.08..15746.53 rows=100180 width=31) (actual time=500.024..548.156 rows=100180 loops=1)
  Sort Key: p.nome, c.nome
  Sort Method: external merge  Disk: 4216kB
  Buffers: shared hit=1348, temp read=527 written=529
  ->  Hash Join  (cost=2084.82..4777.52 rows=100180 width=31) (actual time=49.837..188.279 rows=100180 loops=1)
        Hash Cond: ((pc.id_loja = c.id_loja) AND (pc.id_categoria = c.id_categoria))
        ->  Hash Join  (cost=1922.75..4089.50 rows=100180 width=43) (actual time=46.087..136.070 rows=100180 loops=1)
              Hash Cond: ((pc.id_loja = p.id_loja) AND (pc.id_produto = p.id_produto))
              ->  Seq Scan on produto_categoria pc  (cost=0.00..1640.80 rows=100180 width=24)
              ->  Hash  (cost=1170.50..1170.50 rows=50150 width=35)
                    ->  Seq Scan on produto p  (cost=0.00..1170.50 rows=50150 width=35)
        ->  Hash  (cost=87.03..87.03 rows=5003 width=28)
              ->  Seq Scan on categoria c  (cost=0.00..87.03 rows=5003 width=28)
Execution Time: 560.829 ms
```

### 5.2 Por que o PostgreSQL não usou os índices?

1. **Seletividade nula (retorno de 100% das tabelas):** a Consulta 5 não possui cláusula `WHERE` e lê todas as `100.180` associações de `Produto_Categoria`, todos os `50.150` produtos e todas as `5.003` categorias. Quando praticamente toda a tabela precisa ser visitada, o `Seq Scan` lê as páginas sequencialmente com custo muito menor do que percorrer uma árvore B+ e realizar milhares de acessos aleatórios.
2. **Estratégia de junção (`Hash Join`):** para unir grandes volumes sem filtro seletivo, `Hash Join` sobre `Seq Scan` é mais barato que `Nested Loop` com buscas em índice por linha.
3. **`ORDER BY` multi-tabela (`p.nome, c.nome`):** o índice `idx_produto_nome` ordena apenas `Produto.nome`, mas a consulta ordena pelo par `(p.nome, c.nome)` após a junção com `Categoria` via `Hash Join` (que não preserva ordem). Assim, um `Sort` explícito continua sendo necessário de qualquer forma.
4. **Comportamento na carga inicial reduzida:** na massa pequena de [02_carga_catalogo_download.sql](./02_carga_catalogo_download.sql) (3 lojas, 150 produtos), o mesmo fenômeno ocorre ainda mais cedo — tabelas pequenas cabem em pouquíssimas páginas de memória, tornando `Seq Scan` mais barato que qualquer `Index Scan`.
