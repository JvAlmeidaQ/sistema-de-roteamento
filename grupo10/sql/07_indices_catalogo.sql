-- ============================================================
-- 1. PRODUTO: cobertura por loja e preço (inclui ativo e nome)
-- Acelera agregações por loja (ex.: AVG(preco) na subconsulta
-- correlacionada da Consulta Extra 10) via Index Only Scan.
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_produto_loja_preco
    ON Produto (id_loja, preco)
    INCLUDE (ativo, nome);

-- ============================================================
-- 2. PRODUTO: índice parcial para produtos ativos por loja/preço
-- Acelera consultas no catálogo ativo da loja (vw_produtos_ativos,
-- filtros de faixa de preço ordenados por preco e consulta externa
-- da Consulta Extra 10) sem ler linhas inativas.
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_produto_ativos_loja_preco
    ON Produto (id_loja, preco)
    INCLUDE (id_produto, nome)
    WHERE ativo = TRUE;

-- ============================================================
-- 3. PRODUTO: índice por nome
-- Acelera buscas e ordenações por nome do produto quando há
-- seletividade (ex.: prefixo/intervalo ou TOP-N com LIMIT).
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_produto_nome
    ON Produto (nome);

-- ============================================================
-- 4. PRODUTO_CATEGORIA: liderança por (id_loja, id_categoria)
-- Acelera a Consulta Extra 9 (GROUP BY id_loja e COUNT(DISTINCT
-- id_categoria)) permitindo Index Only Scan já ordenado e Merge Join,
-- além de listagens de produtos de uma categoria específica da loja.
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_produto_categoria_loja_cat
    ON Produto_Categoria (id_loja, id_categoria, id_produto);

-- ============================================================
-- 5. PRODUTO_CATEGORIA: liderança por (id_loja, id_produto)
-- A PK atual é (id_produto, id_categoria), sem id_loja na frente.
-- Este índice acelera a função fn_catalogo_validar_minimo_uma_categoria
-- (trigger RR18) e junções iniciadas por Produto filtradas por loja.
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_produto_categoria_loja_prod
    ON Produto_Categoria (id_loja, id_produto, id_categoria);

-- ============================================================
-- 6. LOJA: índice na chave estrangeira id_lojista
-- PostgreSQL não cria índice automático em FKs; acelera buscas das
-- lojas pertencentes a um lojista e verificações de DELETE RESTRICT.
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_loja_lojista
    ON Loja (id_lojista);

-- ============================================================
-- 7. CATEGORIA: listagem ordenada de categorias por loja
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_categoria_loja_nome
    ON Categoria (id_loja, nome);

ANALYZE;
