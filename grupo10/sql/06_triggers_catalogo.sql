CREATE OR REPLACE FUNCTION fn_catalogo_validar_minimo_uma_categoria(
    p_id_loja BIGINT,
    p_id_produto BIGINT
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM Produto AS p
        WHERE p.id_loja = p_id_loja
          AND p.id_produto = p_id_produto
    )
    AND NOT EXISTS (
        SELECT 1
        FROM Produto_Categoria AS pc
        WHERE pc.id_loja = p_id_loja
          AND pc.id_produto = p_id_produto
    ) THEN
        RAISE EXCEPTION
            '[RR18] O produto % da loja % deve estar associado a pelo menos uma categoria.',
            p_id_produto,
            p_id_loja
        USING
            ERRCODE = '23514',
            CONSTRAINT = 'rr18_produto_minimo_uma_categoria';
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION fn_catalogo_trg_produto_exige_categoria()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM fn_catalogo_validar_minimo_uma_categoria(
        NEW.id_loja,
        NEW.id_produto
    );

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS ct_catalogo_produto_exige_categoria
ON Produto;

CREATE CONSTRAINT TRIGGER ct_catalogo_produto_exige_categoria
AFTER INSERT ON Produto
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION fn_catalogo_trg_produto_exige_categoria();

CREATE OR REPLACE FUNCTION fn_catalogo_trg_associacao_exige_categoria()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM fn_catalogo_validar_minimo_uma_categoria(
        OLD.id_loja,
        OLD.id_produto
    );

    IF TG_OP = 'UPDATE'
       AND (
           NEW.id_loja IS DISTINCT FROM OLD.id_loja
           OR NEW.id_produto IS DISTINCT FROM OLD.id_produto
       ) THEN
        PERFORM fn_catalogo_validar_minimo_uma_categoria(
            NEW.id_loja,
            NEW.id_produto
        );
    END IF;

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS ct_catalogo_associacao_exige_categoria
ON Produto_Categoria;

CREATE CONSTRAINT TRIGGER ct_catalogo_associacao_exige_categoria
AFTER DELETE OR UPDATE ON Produto_Categoria
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION fn_catalogo_trg_associacao_exige_categoria();