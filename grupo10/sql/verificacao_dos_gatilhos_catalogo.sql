-- ============================================================
-- TESTE 1A - TRIGGER 1: CENÁRIO BARRADO
-- Regra: um Produto não pode terminar a transação sem Categoria.
-- Operação: inserir Produto e não criar associação.
-- Resultado esperado: SQLSTATE 23514, capturado pelo bloco de teste.
-- ============================================================

DO $$
DECLARE
    v_id_loja BIGINT;
    v_nome_constraint TEXT;
BEGIN
    SELECT l.id_loja
      INTO v_id_loja
      FROM Loja AS l
     ORDER BY l.id_loja
     LIMIT 1;

    IF v_id_loja IS NULL THEN
        RAISE EXCEPTION 'Não há Loja cadastrada. Execute a carga de dados antes dos testes.';
    END IF;

    BEGIN
        INSERT INTO Produto (id_loja, nome, preco)
        VALUES (v_id_loja, 'TESTE_RR18_T1_BARRADO', 10.00);

        SET CONSTRAINTS ct_catalogo_produto_exige_categoria IMMEDIATE;

        RAISE EXCEPTION 'O teste deveria ter sido barrado, mas o gatilho permitiu o Produto sem Categoria.'
            USING ERRCODE = 'PZ001';

    EXCEPTION
        WHEN SQLSTATE '23514' THEN
            GET STACKED DIAGNOSTICS v_nome_constraint = CONSTRAINT_NAME;

            IF v_nome_constraint = 'rr18_produto_minimo_uma_categoria' THEN
                RAISE NOTICE 'OK - TESTE 1A: o gatilho 1 barrou a inserção de Produto sem Categoria.';
            ELSE
                RAISE;
            END IF;

        WHEN SQLSTATE 'PZ001' THEN
            RAISE;
    END;
END;
$$;


-- ============================================================
-- TESTE 1B - TRIGGER 1: CENÁRIO PASSANDO
-- Regra: o Produto pode ser inserido antes da associação, desde que
-- receba ao menos uma Categoria antes da verificação da transação.
-- Operação: inserir Produto e associá-lo a uma Categoria.
-- Resultado esperado: operação aceita pelo gatilho.
-- ============================================================

DO $$
DECLARE
    v_id_loja BIGINT;
    v_id_categoria BIGINT;
    v_id_produto BIGINT;
    v_nome_constraint TEXT;
BEGIN
    SELECT c.id_loja, c.id_categoria
      INTO v_id_loja, v_id_categoria
      FROM Categoria AS c
     ORDER BY c.id_loja, c.id_categoria
     LIMIT 1;

    IF v_id_loja IS NULL THEN
        RAISE EXCEPTION 'Não há Categoria cadastrada. Execute a carga de dados antes dos testes.';
    END IF;

    BEGIN
        INSERT INTO Produto (id_loja, nome, preco)
        VALUES (v_id_loja, 'TESTE_RR18_T1_PASSANDO', 12.00)
        RETURNING id_produto INTO v_id_produto;

        INSERT INTO Produto_Categoria (id_produto, id_categoria, id_loja)
        VALUES (v_id_produto, v_id_categoria, v_id_loja);

        SET CONSTRAINTS ct_catalogo_produto_exige_categoria IMMEDIATE;

        RAISE EXCEPTION 'FIM_TESTE_COM_ROLLBACK' USING ERRCODE = 'PZ001';

    EXCEPTION
        WHEN SQLSTATE '23514' THEN
            GET STACKED DIAGNOSTICS v_nome_constraint = CONSTRAINT_NAME;

            IF v_nome_constraint = 'rr18_produto_minimo_uma_categoria' THEN
                RAISE EXCEPTION 'FALHA - TESTE 1B: o gatilho 1 bloqueou um Produto que recebeu Categoria.';
            ELSE
                RAISE;
            END IF;

        WHEN SQLSTATE 'PZ001' THEN
            RAISE NOTICE 'OK - TESTE 1B: o gatilho 1 permitiu inserir o Produto com sua Categoria.';
    END;
END;
$$;


-- ============================================================
-- TESTE 2A - TRIGGER 2: CENÁRIO BARRADO
-- Regra: não é permitido remover a última Categoria de um Produto.
-- Operação:
--   1. Criar Produto com uma Categoria;
--   2. Forçar a validação do gatilho 1 (Produto inicialmente válido);
--   3. Excluir sua única associação;
--   4. Forçar a validação do gatilho 2.
-- Resultado esperado: SQLSTATE 23514 no gatilho 2.
-- ============================================================

DO $$
DECLARE
    v_id_loja BIGINT;
    v_id_categoria BIGINT;
    v_id_produto BIGINT;
    v_nome_constraint TEXT;
BEGIN
    SELECT c.id_loja, c.id_categoria
      INTO v_id_loja, v_id_categoria
      FROM Categoria AS c
     ORDER BY c.id_loja, c.id_categoria
     LIMIT 1;

    IF v_id_loja IS NULL THEN
        RAISE EXCEPTION 'Não há Categoria cadastrada. Execute a carga de dados antes dos testes.';
    END IF;

    BEGIN
        INSERT INTO Produto (id_loja, nome, preco)
        VALUES (v_id_loja, 'TESTE_RR18_T2_BARRADO', 14.00)
        RETURNING id_produto INTO v_id_produto;

        INSERT INTO Produto_Categoria (id_produto, id_categoria, id_loja)
        VALUES (v_id_produto, v_id_categoria, v_id_loja);

        SET CONSTRAINTS ct_catalogo_produto_exige_categoria IMMEDIATE;

        DELETE FROM Produto_Categoria
         WHERE id_loja = v_id_loja
           AND id_produto = v_id_produto
           AND id_categoria = v_id_categoria;

        SET CONSTRAINTS ct_catalogo_associacao_exige_categoria IMMEDIATE;

        RAISE EXCEPTION 'O teste deveria ter sido barrado, mas o gatilho permitiu remover a última Categoria.'
            USING ERRCODE = 'PZ001';

    EXCEPTION
        WHEN SQLSTATE '23514' THEN
            GET STACKED DIAGNOSTICS v_nome_constraint = CONSTRAINT_NAME;

            IF v_nome_constraint = 'rr18_produto_minimo_uma_categoria' THEN
                RAISE NOTICE 'OK - TESTE 2A: o gatilho 2 barrou a remoção da última Categoria do Produto.';
            ELSE
                RAISE;
            END IF;

        WHEN SQLSTATE 'PZ001' THEN
            RAISE;
    END;
END;
$$;


-- ============================================================
-- TESTE 2B - TRIGGER 2: CENÁRIO PASSANDO
-- Regra: é permitido remover uma associação se o Produto continuar
-- associado a pelo menos uma outra Categoria.
-- Operação:
--   1. Escolher uma Loja com pelo menos duas Categorias;
--   2. Criar Produto associado às duas Categorias;
--   3. Forçar a validação do gatilho 1;
--   4. Excluir apenas uma associação;
--   5. Forçar a validação do gatilho 2.
-- Resultado esperado: operação aceita pelo gatilho 2.
-- ============================================================

DO $$
DECLARE
    v_id_loja BIGINT;
    v_id_categoria_1 BIGINT;
    v_id_categoria_2 BIGINT;
    v_id_produto BIGINT;
    v_nome_constraint TEXT;
BEGIN
    SELECT
        c.id_loja,
        MIN(c.id_categoria),
        MAX(c.id_categoria)
      INTO
        v_id_loja,
        v_id_categoria_1,
        v_id_categoria_2
      FROM Categoria AS c
     GROUP BY c.id_loja
    HAVING COUNT(*) >= 2
     ORDER BY c.id_loja
     LIMIT 1;

    IF v_id_loja IS NULL THEN
        RAISE EXCEPTION 'Não existe Loja com pelo menos duas Categorias. Cadastre duas Categorias na mesma Loja para executar o TESTE 2B.';
    END IF;

    BEGIN
        INSERT INTO Produto (id_loja, nome, preco)
        VALUES (v_id_loja, 'TESTE_RR18_T2_PASSANDO', 16.00)
        RETURNING id_produto INTO v_id_produto;

        INSERT INTO Produto_Categoria (id_produto, id_categoria, id_loja)
        VALUES
            (v_id_produto, v_id_categoria_1, v_id_loja),
            (v_id_produto, v_id_categoria_2, v_id_loja);

        SET CONSTRAINTS ct_catalogo_produto_exige_categoria IMMEDIATE;

        DELETE FROM Produto_Categoria
         WHERE id_loja = v_id_loja
           AND id_produto = v_id_produto
           AND id_categoria = v_id_categoria_1;

        SET CONSTRAINTS ct_catalogo_associacao_exige_categoria IMMEDIATE;

        RAISE EXCEPTION 'FIM_TESTE_COM_ROLLBACK' USING ERRCODE = 'PZ001';

    EXCEPTION
        WHEN SQLSTATE '23514' THEN
            GET STACKED DIAGNOSTICS v_nome_constraint = CONSTRAINT_NAME;

            IF v_nome_constraint = 'rr18_produto_minimo_uma_categoria' THEN
                RAISE EXCEPTION 'FALHA - TESTE 2B: o gatilho 2 bloqueou a remoção de uma associação mesmo restando outra Categoria.';
            ELSE
                RAISE;
            END IF;

        WHEN SQLSTATE 'PZ001' THEN
            RAISE NOTICE 'OK - TESTE 2B: o gatilho 2 permitiu remover uma associação porque o Produto continuou com outra Categoria.';
    END;
END;
$$;