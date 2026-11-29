-- =================================================================================
-- VERIFICAÇÃO DAS RESTRIÇÕES DE INTEGRIDADE (DDL) — ENTREGA E4 (SEÇÃO 5.3)
-- SGBD: PostgreSQL 18 (as mensagens literais de RESTRICT transcritas nos
-- comentários correspondem à saída do PostgreSQL 18, que difere do texto
-- exibido nas versões 14 a 16).
-- Pré-requisito: 01_esquema.sql e 02_carga.sql.
-- Executar SEM ON_ERROR_STOP: os testes de rejeição geram erro intencionalmente.
-- =================================================================================

-- ---------------------------------------------------------------------------------
-- RN10 / RR14: O CPF deve conter apenas números e ter exatamente 11 dígitos.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a check constraint
--                     ck_pessoa_cpf (CPF com letra).
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO pessoa (nome, cpf, email)
VALUES ('Teste', '0000000000A', 'teste@exemplo.com');

-- ERRO DO BANCO:
-- ERROR:  new row for relation "pessoa" violates check constraint "ck_pessoa_cpf"
-- DETAIL:  Failing row contains (301, Teste, 0000000000A, teste@exemplo.com).


-- ---------------------------------------------------------------------------------
-- RN10 / RR14: O CPF deve conter apenas números e ter exatamente 11 dígitos.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a check constraint
--                     ck_pessoa_cpf (CPF com 10 dígitos).
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO pessoa (nome, cpf, email)
VALUES ('Teste', '1234567890', 'teste@exemplo.com');

-- ERRO DO BANCO:
-- ERROR:  new row for relation "pessoa" violates check constraint "ck_pessoa_cpf"
-- DETAIL:  Failing row contains (302, Teste, 1234567890 , teste@exemplo.com).


-- ---------------------------------------------------------------------------------
-- RN10 / RR14: O CPF deve conter apenas números e ter exatamente 11 dígitos
--       (UPDATE inválido).
-- Resultado esperado: O banco deve rejeitar a alteração, pois viola a check constraint
--                     ck_pessoa_cpf (CPF com máscara).
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
UPDATE pessoa
SET cpf = '000.000.001'
WHERE id_pessoa = 1;

-- ERRO DO BANCO:
-- ERROR:  new row for relation "pessoa" violates check constraint "ck_pessoa_cpf"
-- DETAIL:  Failing row contains (1, Bruno Silva, 000.000.001, pessoa1@exemplo.com).


-- ---------------------------------------------------------------------------------
-- Obrigatoriedade / Domínio de Pessoa: O nome da pessoa não pode ser vazio ou
--       composto apenas por espaços (ck_pessoa_nome).
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola ck_pessoa_nome.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO pessoa (nome, cpf, email)
VALUES ('   ', '99999999991', 'nomevazio@exemplo.com');

-- ERRO DO BANCO:
-- ERROR:  new row for relation "pessoa" violates check constraint "ck_pessoa_nome"
-- DETAIL:  Failing row contains (303,    , 99999999991, nomevazio@exemplo.com).


-- ---------------------------------------------------------------------------------
-- Domínio de Pessoa: O e-mail deve possuir formato válido (ck_pessoa_email).
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola ck_pessoa_email.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO pessoa (nome, cpf, email)
VALUES ('Teste Email', '99999999992', 'email_invalido');

-- ERRO DO BANCO:
-- ERROR:  new row for relation "pessoa" violates check constraint "ck_pessoa_email"
-- DETAIL:  Failing row contains (304, Teste Email, 99999999992, email_invalido).


-- ---------------------------------------------------------------------------------
-- RN10 / RR14 (Seção 2): o CPF é único — duas pessoas não podem ter o mesmo CPF.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a unique constraint
--                     uq_pessoa_cpf (CPF da pessoa 1).
-- SQLSTATE esperado: 23505 (unique_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO pessoa (nome, cpf, email)
VALUES ('Teste', '00000000001', 'teste@exemplo.com');

-- ERRO DO BANCO:
-- ERROR:  duplicate key value violates unique constraint "uq_pessoa_cpf"
-- DETAIL:  Key (cpf)=(00000000001) already exists.


-- ---------------------------------------------------------------------------------
-- Chave candidata de Pessoa (Seção 2): o e-mail é único (UPDATE inválido).
-- Resultado esperado: O banco deve rejeitar a alteração, pois viola a unique constraint
--                     uq_pessoa_email (pessoa 2 recebendo o e-mail da pessoa 1).
-- SQLSTATE esperado: 23505 (unique_violation).
-- ---------------------------------------------------------------------------------
UPDATE pessoa
SET email = 'pessoa1@exemplo.com'
WHERE id_pessoa = 2;

-- ERRO DO BANCO:
-- ERROR:  duplicate key value violates unique constraint "uq_pessoa_email"
-- DETAIL:  Key (email)=(pessoa1@exemplo.com) already exists.


-- ---------------------------------------------------------------------------------
-- RR14: O CEP deve ser numérico e ter exatamente 8 dígitos.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a check constraint
--                     ck_endereco_cep (CEP com hífen).
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO endereco (logradouro, numero, bairro, cep, cidade, estado)
VALUES ('Rua Teste', '1', 'Centro', '36000-00', 'Juiz de Fora', 'MG');

-- ERRO DO BANCO:
-- ERROR:  new row for relation "endereco" violates check constraint "ck_endereco_cep"
-- DETAIL:  Failing row contains (331, Rua Teste, 1, Centro, 36000-00, Juiz de Fora, MG).


-- ---------------------------------------------------------------------------------
-- RR14: A sigla do estado (UF) deve ter 2 caracteres.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a check constraint
--                     ck_endereco_estado (UF com 1 caractere).
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO endereco (logradouro, numero, bairro, cep, cidade, estado)
VALUES ('Rua Teste', '1', 'Centro', '36000000', 'Juiz de Fora', 'M');

-- ERRO DO BANCO:
-- ERROR:  new row for relation "endereco" violates check constraint "ck_endereco_estado"
-- DETAIL:  Failing row contains (332, Rua Teste, 1, Centro, 36000000, Juiz de Fora, M ).


-- ---------------------------------------------------------------------------------
-- Chave candidata de Endereco: A combinação (logradouro, numero, cep) deve ser única.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a unique constraint
--                     uq_endereco_logradouro_numero_cep (duplicando o endereço 1).
-- SQLSTATE esperado: 23505 (unique_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO endereco (logradouro, numero, bairro, cep, cidade, estado)
SELECT logradouro, numero, bairro, cep, cidade, estado
FROM endereco
WHERE id_endereco = 1;

-- ERRO DO BANCO:
-- ERROR:  duplicate key value violates unique constraint "uq_endereco_logradouro_numero_cep"
-- DETAIL:  Key (logradouro, numero, cep)=(Avenida Barão do Rio Branco, 11, 36025000) already exists.


-- ---------------------------------------------------------------------------------
-- Domínio de Telefone: O número de telefone deve conter apenas 10 ou 11 dígitos
--       numéricos (ck_telefone_numero).
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola ck_telefone_numero.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO telefone (id_pessoa, numero, tipo)
VALUES (1, '329999', 'celular');

-- ERRO DO BANCO:
-- ERROR:  new row for relation "telefone" violates check constraint "ck_telefone_numero"
-- DETAIL:  Failing row contains (1, 329999, celular).


-- ---------------------------------------------------------------------------------
-- Integridade referencial (Seção 2): Telefone.id_pessoa referencia Pessoa.id_pessoa.
--       Todo telefone pertence a uma pessoa cadastrada.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a chave estrangeira
--                     fk_telefone_pessoa (pessoa 999999 não existe).
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO telefone (id_pessoa, numero, tipo)
VALUES (999999, '32999999999', 'celular');

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "telefone" violates foreign key constraint "fk_telefone_pessoa"
-- DETAIL:  Key (id_pessoa)=(999999) is not present in table "pessoa".


-- ---------------------------------------------------------------------------------
-- Unicidade de Telefone (Seção 2): a chave de Telefone é (id_pessoa, numero).
--       A mesma pessoa não pode cadastrar o mesmo número duas vezes.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a chave primária
--                     pk_telefone (celular já cadastrado da pessoa 1).
-- SQLSTATE esperado: 23505 (unique_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO telefone (id_pessoa, numero, tipo)
VALUES (1, '32990000001', 'celular');

-- ERRO DO BANCO:
-- ERROR:  duplicate key value violates unique constraint "pk_telefone"
-- DETAIL:  Key (id_pessoa, numero)=(1, 32990000001) already exists.


-- ---------------------------------------------------------------------------------
-- Integridade referencial (Seção 2): Pessoa_Endereco.id_endereco referencia
--       Endereco.id_endereco. Só é possível vincular uma pessoa a um endereço cadastrado.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a chave estrangeira
--                     fk_pessoa_endereco_endereco (endereço 999999 não existe).
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO pessoa_endereco (id_pessoa, id_endereco)
VALUES (1, 999999);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "pessoa_endereco" violates foreign key constraint "fk_pessoa_endereco_endereco"
-- DETAIL:  Key (id_endereco)=(999999) is not present in table "endereco".


-- ---------------------------------------------------------------------------------
-- Integridade referencial (Seção 2): Entregador.id_pessoa referencia Pessoa.id_pessoa.
--       O papel de entregador só pode ser atribuído a uma pessoa cadastrada.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a chave estrangeira
--                     fk_entregador_pessoa (pessoa 999999 não existe).
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO entregador (id_pessoa, tipo_veiculo)
VALUES (999999, 'moto');

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "entregador" violates foreign key constraint "fk_entregador_pessoa"
-- DETAIL:  Key (id_pessoa)=(999999) is not present in table "pessoa".


-- ---------------------------------------------------------------------------------
-- Integridade referencial (Seção 2): Lojista.id_pessoa referencia Pessoa.id_pessoa.
--       O papel de lojista só pode ser atribuído a uma pessoa cadastrada.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a chave estrangeira
--                     fk_lojista_pessoa (pessoa 999999 não existe).
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO lojista (id_pessoa)
VALUES (999999);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "lojista" violates foreign key constraint "fk_lojista_pessoa"
-- DETAIL:  Key (id_pessoa)=(999999) is not present in table "pessoa".


-- ---------------------------------------------------------------------------------
-- Endereço atual do cliente (Seção 2): a chave estrangeira composta
--       (id_pessoa, id_endereco_atual) References Pessoa_Endereco garante que o
--       endereço atual seja um dos endereços cadastrados pela própria pessoa.
--       O endereço 2 existe, mas pertence à pessoa 2, e não ao cliente 101.
-- Resultado esperado: O banco deve rejeitar a alteração, pois viola a chave estrangeira
--                     composta fk_cliente_endereco_atual.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
UPDATE cliente
SET id_endereco_atual = 2
WHERE id_pessoa = 101;

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "cliente" violates foreign key constraint "fk_cliente_endereco_atual"
-- DETAIL:  Key (id_pessoa, id_endereco_atual)=(101, 2) is not present in table "pessoa_endereco".


-- ---------------------------------------------------------------------------------
-- Endereço atual do cliente (Seção 2): mesma regra, no cadastro de um novo
--       cliente. A pessoa 1 não possui o endereço 2.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a chave estrangeira
--                     composta fk_cliente_endereco_atual.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO cliente (id_pessoa, id_endereco_atual)
VALUES (1, 2);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "cliente" violates foreign key constraint "fk_cliente_endereco_atual"
-- DETAIL:  Key (id_pessoa, id_endereco_atual)=(1, 2) is not present in table "pessoa_endereco".


-- ---------------------------------------------------------------------------------
-- Integridade Referencial (DELETE): um endereço vinculado a alguma pessoa não
--       pode ser excluído (ON DELETE RESTRICT em fk_pessoa_endereco_endereco).
--       Os endereços são imutáveis e compartilhados entre moradores (Seção 2).
-- Resultado esperado: O banco deve rejeitar a exclusão por violação de chave estrangeira
--                     (fk_pessoa_endereco_endereco).
-- SQLSTATE esperado: 23001 (restrict_violation).
-- ---------------------------------------------------------------------------------
DELETE FROM endereco
WHERE id_endereco = 1;

-- ERRO DO BANCO:
-- ERROR:  update or delete on table "endereco" violates RESTRICT setting of foreign key constraint "fk_pessoa_endereco_endereco" on table "pessoa_endereco"
-- DETAIL:  Key (id_endereco)=(1) is referenced from table "pessoa_endereco".


-- ---------------------------------------------------------------------------------
-- Integridade Referencial (DELETE): o vínculo que é o endereço atual de um
--       cliente não pode ser excluído enquanto o cliente o estiver usando
--       (ON DELETE NO ACTION em fk_cliente_endereco_atual).
-- Resultado esperado: O banco deve rejeitar a exclusão por violação da chave estrangeira
--                     composta (fk_cliente_endereco_atual).
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
DELETE FROM pessoa_endereco
WHERE id_pessoa = 101 AND id_endereco = 101;

-- ERRO DO BANCO:
-- ERROR:  update or delete on table "pessoa_endereco" violates foreign key constraint "fk_cliente_endereco_atual" on table "cliente"
-- DETAIL:  Key (id_pessoa, id_endereco)=(101, 101) is still referenced from table "cliente".


-- ---------------------------------------------------------------------------------
-- Integridade Referencial (ON UPDATE RESTRICT): alterar a PK de pessoa_endereco
--       enquanto ela é referenciada por cliente.id_endereco_atual é bloqueado.
-- Resultado esperado: O banco deve rejeitar a alteração por violação da FK
--                     fk_cliente_endereco_atual.
-- SQLSTATE esperado: 23001 (restrict_violation).
-- ---------------------------------------------------------------------------------
UPDATE pessoa_endereco
SET id_endereco = 2
WHERE id_pessoa = 101 AND id_endereco = 101;

-- ERRO DO BANCO:
-- ERROR:  update or delete on table "pessoa_endereco" violates RESTRICT setting of foreign key constraint "fk_cliente_endereco_atual" on table "cliente"
-- DETAIL:  Key (id_pessoa, id_endereco)=(101, 101) is referenced from table "cliente".



-- =================================================================================
-- SUBDOMÍNIO: CATÁLOGO
-- =================================================================================

-- =================================================================================
-- 1. INSERT
-- =================================================================================

-- ---------------------------------------------------------------------------------
-- RN10 — CNPJ deve conter exatamente 14 dígitos numéricos (caractere inválido).
-- Esperado: rejeição pela CHECK ck_loja_cnpj.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO loja (id_lojista, id_endereco, cnpj, nome, telefone,
                  status_funcionamento, tempo_entrega_estimado, taxa_entrega)
VALUES (1, 1, '1234567890123X', 'LOJA CNPJ INVALIDO', '(32) 3000-0001',
        'aberta', 30, 5.00);

-- ERRO DO BANCO:
-- ERROR:  new row for relation "loja" violates check constraint "ck_loja_cnpj"
-- DETAIL:  Failing row contains (121, 1, 1, null, 1234567890123X, LOJA CNPJ INVALIDO, (32) 3000-0001, aberta, 30, 5.00).


-- ---------------------------------------------------------------------------------
-- RN10 — CNPJ deve conter exatamente 14 dígitos numéricos (13 dígitos).
-- Esperado: rejeição pela CHECK ck_loja_cnpj.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO loja (id_lojista, id_endereco, cnpj, nome, telefone,
                  status_funcionamento, tempo_entrega_estimado, taxa_entrega)
VALUES (81, 1, '1234567890123', 'LOJA CNPJ 13 DIGITOS', '(32) 3000-0001',
        'aberta', 30, 5.00);

-- ERRO DO BANCO:
-- ERROR:  new row for relation "loja" violates check constraint "ck_loja_cnpj"
-- DETAIL:  Failing row contains (122, 81, 1, null, 1234567890123 , LOJA CNPJ 13 DIGITOS, (32) 3000-0001, aberta, 30, 5.00).


-- ---------------------------------------------------------------------------------
-- Regra de integridade — CNPJ deve ser único.
-- Esperado: rejeição pela UNIQUE uq_loja_cnpj.
-- SQLSTATE esperado: 23505 (unique_violation).
-- O CNPJ informado precisa ser igual ao de uma loja já cadastrada.
-- ---------------------------------------------------------------------------------
INSERT INTO loja (id_lojista, id_endereco, cnpj, nome, telefone,
                  status_funcionamento, tempo_entrega_estimado, taxa_entrega)
VALUES (1, 1, '12345678000195', 'LOJA CNPJ DUPLICADO', '(32) 3000-0002',
        'aberta', 30, 5.00);

-- ERRO DO BANCO:
-- ERROR:  duplicate key value violates unique constraint "uq_loja_cnpj"
-- DETAIL:  Key (cnpj)=(12345678000195) already exists.


-- ---------------------------------------------------------------------------------
-- Regra de integridade — Loja deve referenciar um Lojista existente.
-- Esperado: rejeição pela FK fk_loja_lojista.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO loja (id_lojista, id_endereco, cnpj, nome, telefone,
                  status_funcionamento, tempo_entrega_estimado, taxa_entrega)
VALUES (-999999999, 1, '98765432000199', 'LOJA SEM LOJISTA', '(32) 3000-0003',
        'aberta', 30, 5.00);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "loja" violates foreign key constraint "fk_loja_lojista"
-- DETAIL:  Key (id_lojista)=(-999999999) is not present in table "lojista".


-- ---------------------------------------------------------------------------------
-- RN09 — Preço do Produto deve ser maior que zero.
-- Esperado: rejeição pela CHECK ck_produto_preco.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO produto (id_loja, nome, descricao, preco, ativo)
VALUES (1, 'PRODUTO PRECO ZERO', 'Teste RN09', 0, TRUE);

-- ERRO DO BANCO:
-- ERROR:  new row for relation "produto" violates check constraint "ck_produto_preco"
-- DETAIL:  Failing row contains (601, 1, PRODUTO PRECO ZERO, Teste RN09, 0.00, t).


-- ---------------------------------------------------------------------------------
-- Regra de integridade — Produto deve pertencer a uma Loja existente.
-- Esperado: rejeição pela FK fk_produto_loja.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO produto (id_loja, nome, descricao, preco, ativo)
VALUES (-999999999, 'PRODUTO SEM LOJA', 'Teste de FK', 10.00, TRUE);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "produto" violates foreign key constraint "fk_produto_loja"
-- DETAIL:  Key (id_loja)=(-999999999) is not present in table "loja".


-- ---------------------------------------------------------------------------------
-- Regra de integridade — Nome da Categoria é obrigatório.
-- Esperado: rejeição por NOT NULL em categoria.nome.
-- SQLSTATE esperado: 23502 (not_null_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO categoria (id_loja, nome)
VALUES (1, NULL);

-- ERRO DO BANCO:
-- ERROR:  null value in column "nome" of relation "categoria" violates not-null constraint
-- DETAIL:  Failing row contains (601, 1, null).


-- ---------------------------------------------------------------------------------
-- RF07/RN01 — status_funcionamento aceita somente 'aberta' ou 'fechada'.
-- Esperado: rejeição pela enumeração status_funcionamento.
-- SQLSTATE esperado: 22P02 (invalid_text_representation).
-- ---------------------------------------------------------------------------------
INSERT INTO loja (id_lojista, id_endereco, cnpj, nome, telefone,
                  status_funcionamento, tempo_entrega_estimado, taxa_entrega)
VALUES (1, 1, '98765432000270', 'LOJA STATUS INVALIDO', '(32) 3000-0004',
        'em_manutencao'::status_funcionamento, 30, 5.00);

-- ERRO DO BANCO:
-- ERROR:  invalid input value for enum status_funcionamento: "em_manutencao"
-- LINE 4:         'em_manutencao'::status_funcionamento, 30, 5.00);


-- ---------------------------------------------------------------------------------
-- Regra de integridade (Seção 2) — Produto e Categoria associados devem pertencer à mesma Loja.
-- Esperado: rejeição pela FK composta fk_produto_categoria_categoria.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- Premissa: Produto 1 pertence à Loja 1 e Categoria 6 à Loja 2.
-- ---------------------------------------------------------------------------------
INSERT INTO produto_categoria (id_loja, id_produto, id_categoria)
VALUES (1, 1, 6);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "produto_categoria" violates foreign key constraint "fk_produto_categoria_categoria"
-- DETAIL:  Key (id_loja, id_categoria)=(1, 6) is not present in table "categoria".


-- ---------------------------------------------------------------------------------
-- Regra de integridade — A associação Produto/Categoria não pode se repetir.
-- Esperado: rejeição pela PK pk_produto_categoria.
-- SQLSTATE esperado: 23505 (unique_violation).
-- Premissa: a associação (Produto 1, Categoria 1) já existe.
-- ---------------------------------------------------------------------------------
INSERT INTO produto_categoria (id_loja, id_produto, id_categoria)
VALUES (1, 1, 1);

-- ERRO DO BANCO:
-- ERROR:  duplicate key value violates unique constraint "pk_produto_categoria"
-- DETAIL:  Key (id_produto, id_categoria)=(1, 1) already exists.


-- =================================================================================
-- 2. UPDATE
-- =================================================================================

-- ---------------------------------------------------------------------------------
-- RN09 — Preço do Produto deve continuar maior que zero.
-- Esperado: rejeição pela CHECK ck_produto_preco.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
UPDATE produto SET preco = -1.00 WHERE id_produto = 1;

-- ERRO DO BANCO:
-- ERROR:  new row for relation "produto" violates check constraint "ck_produto_preco"
-- DETAIL:  Failing row contains (1, 1, Água mineral 500 ml - Loja 1, Produto de catálogo #1 da loja 1, -1.00, t).


-- ---------------------------------------------------------------------------------
-- Regra de integridade — Nome do Produto é obrigatório.
-- Esperado: rejeição por NOT NULL em produto.nome.
-- SQLSTATE esperado: 23502 (not_null_violation).
-- ---------------------------------------------------------------------------------
UPDATE produto SET nome = NULL WHERE id_produto = 1;

-- ERRO DO BANCO:
-- ERROR:  null value in column "nome" of relation "produto" violates not-null constraint
-- DETAIL:  Failing row contains (1, 1, null, Produto de catálogo #1 da loja 1, 9.00, t).


-- ---------------------------------------------------------------------------------
-- Regra de integridade (Seção 2) — A associação não pode apontar para loja diferente da loja
-- à qual Produto 1 e Categoria 1 pertencem.
-- Esperado: rejeição por uma das FKs compostas de Produto_Categoria.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
UPDATE produto_categoria
SET id_loja = 2
WHERE id_produto = 1 AND id_categoria = 1;

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "produto_categoria" violates foreign key constraint "fk_produto_categoria_produto"
-- DETAIL:  Key (id_loja, id_produto)=(2, 1) is not present in table "produto".


-- ---------------------------------------------------------------------------------
-- Regra de integridade — Tempo estimado de entrega deve ser positivo.
-- Esperado: rejeição pela CHECK ck_loja_tempo_entrega.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
UPDATE loja SET tempo_entrega_estimado = 0 WHERE id_loja = 1;

-- ERRO DO BANCO:
-- ERROR:  new row for relation "loja" violates check constraint "ck_loja_tempo_entrega"
-- DETAIL:  Failing row contains (1, 81, 1, null, 12345678000195, Empório Central #1, 3232100001, aberta, 0, 4.75).


-- ---------------------------------------------------------------------------------
-- Regra de integridade — Taxa de entrega não pode ser negativa.
-- Esperado: rejeição pela CHECK ck_loja_taxa_entrega.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
UPDATE loja SET taxa_entrega = -0.01 WHERE id_loja = 1;

-- ERRO DO BANCO:
-- ERROR:  new row for relation "loja" violates check constraint "ck_loja_taxa_entrega"
-- DETAIL:  Failing row contains (1, 81, 1, null, 12345678000195, Empório Central #1, 3232100001, aberta, 21, -0.01).


-- ---------------------------------------------------------------------------------
-- Regra de integridade — Categoria deve referenciar uma Loja existente.
-- Esperado: rejeição pela FK de Categoria para Loja.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
UPDATE categoria SET id_loja = -999999999 WHERE id_categoria = 1;

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "categoria" violates foreign key constraint "fk_categoria_loja"
-- DETAIL:  Key (id_loja)=(-999999999) is not present in table "loja".


-- =================================================================================
-- 3. DELETE
-- =================================================================================

-- ---------------------------------------------------------------------------------
-- Regra de integridade — Não excluir Lojista que possui Loja (ON DELETE RESTRICT).
-- Esperado: rejeição pela FK fk_loja_lojista.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
DELETE FROM lojista WHERE id_pessoa = 81;

-- ERRO DO BANCO:
-- ERROR:  update or delete on table "lojista" violates RESTRICT setting of foreign key constraint "fk_loja_lojista" on table "loja"
-- DETAIL:  Key (id_pessoa)=(81) is referenced from table "loja".


-- ---------------------------------------------------------------------------------
-- Regra de integridade — Não excluir Endereco utilizado por Loja (ON DELETE RESTRICT).
-- Esperado: rejeição pela FK fk_loja_endereco.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
DELETE FROM endereco WHERE id_endereco = 1;

-- ERRO DO BANCO:
-- ERROR:  update or delete on table "endereco" violates RESTRICT setting of foreign key constraint "fk_loja_endereco" on table "loja"
-- DETAIL:  Key (id_endereco)=(1) is referenced from table "loja".



-- =================================================================================
-- SUBDOMÍNIO: COMÉRCIO E FINANÇAS
-- =================================================================================

-- ---------------------------------------------------------------------------------
-- RR10: Coerência aritmética dos totais do Pedido (valor_total = subtotal + taxa_entrega + taxa_servico)
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a check constraint
--                     ck_pedido_valor_total.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO pedido (id_loja, id_cliente, id_endereco, forma_pagamento,
                    subtotal, taxa_entrega, taxa_servico, valor_total)
VALUES (1, 101, 101, 'pix', 80.00, 7.00, 5.00, 100.00);

-- ERRO DO BANCO:
-- ERROR:  new row for relation "pedido" violates check constraint "ck_pedido_valor_total"
-- DETAIL:  Failing row contains (200001, 1, 101, 101, null, null, null, solicitado, ..., pix, 80.00, 7.00, 5.00, 100.00).


-- ---------------------------------------------------------------------------------
-- RR10 / RN09: Subtotal negativo em Pedido (UPDATE inválido)
-- Resultado esperado: O banco deve rejeitar a alteração, pois viola a check constraint
--                     ck_pedido_subtotal.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
UPDATE pedido
SET subtotal = -10.00
WHERE id_pedido = 1;

-- ERRO DO BANCO:
-- ERROR:  new row for relation "pedido" violates check constraint "ck_pedido_subtotal"
-- DETAIL:  Failing row contains (...).


-- ---------------------------------------------------------------------------------
-- Domínio de Pedido: Taxa de entrega não pode ser negativa (ck_pedido_taxa_entrega).
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola ck_pedido_taxa_entrega.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO pedido (id_loja, id_cliente, id_endereco, forma_pagamento,
                    subtotal, taxa_entrega, taxa_servico, valor_total)
VALUES (1, 101, 101, 'pix', 50.00, -1.00, 2.50, 51.50);

-- ERRO DO BANCO:
-- ERROR:  new row for relation "pedido" violates check constraint "ck_pedido_taxa_entrega"


-- ---------------------------------------------------------------------------------
-- Domínio de Pedido: Taxa de serviço não pode ser negativa (ck_pedido_taxa_servico).
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola ck_pedido_taxa_servico.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO pedido (id_loja, id_cliente, id_endereco, forma_pagamento,
                    subtotal, taxa_entrega, taxa_servico, valor_total)
VALUES (1, 101, 101, 'pix', 50.00, 5.00, -1.00, 54.00);

-- ERRO DO BANCO:
-- ERROR:  new row for relation "pedido" violates check constraint "ck_pedido_taxa_servico"


-- ---------------------------------------------------------------------------------
-- Integridade Referencial de Pedido: Loja inexistente (fk_pedido_loja).
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola fk_pedido_loja.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO pedido (id_loja, id_cliente, id_endereco, forma_pagamento,
                    subtotal, taxa_entrega, taxa_servico, valor_total)
VALUES (999999, 101, 101, 'pix', 50.00, 5.00, 2.50, 57.50);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "pedido" violates foreign key constraint "fk_pedido_loja"


-- ---------------------------------------------------------------------------------
-- Integridade Referencial de Pedido: Cliente inexistente (fk_pedido_cliente).
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola fk_pedido_cliente.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO pedido (id_loja, id_cliente, id_endereco, forma_pagamento,
                    subtotal, taxa_entrega, taxa_servico, valor_total)
VALUES (1, 999999, 101, 'pix', 50.00, 5.00, 2.50, 57.50);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "pedido" violates foreign key constraint "fk_pedido_cliente"


-- ---------------------------------------------------------------------------------
-- Integridade Referencial de Pedido: Endereço inexistente (fk_pedido_endereco).
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola fk_pedido_endereco.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO pedido (id_loja, id_cliente, id_endereco, forma_pagamento,
                    subtotal, taxa_entrega, taxa_servico, valor_total)
VALUES (1, 101, 999999, 'pix', 50.00, 5.00, 2.50, 57.50);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "pedido" violates foreign key constraint "fk_pedido_endereco"


-- ---------------------------------------------------------------------------------
-- RN05: A soma da parcela da loja, da comissão do entregador e da taxa da plataforma
--       deve ser igual ao valor total pago pelo pedido.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a check constraint
--                     ck_divisao_pagamento_soma.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO divisao_pagamento (id_pedido, valor_total, parcela_loja,
                               comissao_entregador, taxa_plataforma)
VALUES (1, 100.00, 80.00, 10.00, 5.00);

-- ERRO DO BANCO:
-- ERROR:  new row for relation "divisao_pagamento" violates check constraint "ck_divisao_pagamento_soma"


-- ---------------------------------------------------------------------------------
-- Domínio de Divisão de Pagamento: Valores negativos para parcela_loja,
--       comissao_entregador e taxa_plataforma são proibidos.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO divisao_pagamento (id_pedido, valor_total, parcela_loja,
                               comissao_entregador, taxa_plataforma)
VALUES (1, 10.00, -5.00, 10.00, 5.00);

INSERT INTO divisao_pagamento (id_pedido, valor_total, parcela_loja,
                               comissao_entregador, taxa_plataforma)
VALUES (1, 10.00, 10.00, -5.00, 5.00);

INSERT INTO divisao_pagamento (id_pedido, valor_total, parcela_loja,
                               comissao_entregador, taxa_plataforma)
VALUES (1, 10.00, 10.00, 5.00, -5.00);


-- ---------------------------------------------------------------------------------
-- RN07: Um pedido não pode misturar Produtos de lojas diferentes.
--       Todos os itens do pedido devem pertencer ao catálogo da mesma Loja.
-- Cenário A: Pedido da Loja 1 e Produto 6 (que pertence à Loja 2), informando id_loja = 2.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a FK composta
--                     fk_item_pedido_loja.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO item_pedido (id_pedido, id_produto, id_loja, quantidade, valor_unitario)
VALUES ((SELECT id_pedido FROM pedido WHERE id_loja = 1 ORDER BY id_pedido LIMIT 1), 6, 2, 1, 25.00);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "item_pedido" violates foreign key constraint "fk_item_pedido_loja"


-- ---------------------------------------------------------------------------------
-- RN07: Um pedido não pode misturar Produtos de lojas diferentes (Cenário B).
-- Cenário B: Pedido da Loja 1 e Produto 6 (da Loja 2), tentando forçar id_loja = 1.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a FK composta
--                     fk_item_produto_loja.
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO item_pedido (id_pedido, id_produto, id_loja, quantidade, valor_unitario)
VALUES ((SELECT id_pedido FROM pedido WHERE id_loja = 1 ORDER BY id_pedido LIMIT 1), 6, 1, 1, 25.00);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "item_pedido" violates foreign key constraint "fk_item_produto_loja"
-- DETAIL:  Key (id_loja, id_produto)=(1, 6) is not present in table "produto".


-- ---------------------------------------------------------------------------------
-- RN06: A nota dada na Avaliação (para a Loja ou para o Entregador) deve ser
--       obrigatoriamente um número inteiro de 1 a 5.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a check constraint
--                     ck_avaliacao_loja_nota.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO avaliacao_loja (id_pedido, nota, comentario)
VALUES (1, -5, 'muito bom o lanche');

-- ERRO DO BANCO:
-- ERROR:  new row for relation "avaliacao_loja" violates check constraint "ck_avaliacao_loja_nota"


-- ---------------------------------------------------------------------------------
-- RN06: Nota fora do intervalo 1 a 5 na Avaliação do Entregador (UPDATE inválido).
-- Resultado esperado: O banco deve rejeitar a alteração, pois viola a check constraint
--                     ck_avaliacao_entregador_nota.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
UPDATE avaliacao_entregador
SET nota = 6
WHERE id_pedido = (SELECT id_pedido FROM avaliacao_entregador ORDER BY id_pedido LIMIT 1);

-- ERRO DO BANCO:
-- ERROR:  new row for relation "avaliacao_entregador" violates check constraint "ck_avaliacao_entregador_nota"


-- ---------------------------------------------------------------------------------
-- Unicidade de Avaliação (PK): Cada Pedido pode ter no máximo 1 avaliação de loja
--       e 1 avaliação de entregador (pk_avaliacao_loja e pk_avaliacao_entregador).
-- SQLSTATE esperado: 23505 (unique_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO avaliacao_loja (id_pedido, nota, comentario)
VALUES ((SELECT id_pedido FROM avaliacao_loja ORDER BY id_pedido LIMIT 1), 5, 'duplicada');

INSERT INTO avaliacao_entregador (id_pedido, nota, comentario)
VALUES ((SELECT id_pedido FROM avaliacao_entregador ORDER BY id_pedido LIMIT 1), 5, 'duplicada');


-- ---------------------------------------------------------------------------------
-- RN09: A quantidade comprada no Item do Pedido deve ser estritamente maior que zero.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a check constraint
--                     ck_item_pedido_quantidade.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO item_pedido (id_pedido, id_produto, id_loja, quantidade, valor_unitario)
VALUES ((SELECT id_pedido FROM pedido WHERE id_loja = 1 ORDER BY id_pedido LIMIT 1), 1, 1, 0, 33.00);

-- ERRO DO BANCO:
-- ERROR:  new row for relation "item_pedido" violates check constraint "ck_item_pedido_quantidade"


-- ---------------------------------------------------------------------------------
-- RN09: O valor unitário no Item do Pedido deve ser estritamente maior que zero.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a check constraint
--                     ck_item_pedido_valor_unitario.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO item_pedido (id_pedido, id_produto, id_loja, quantidade, valor_unitario)
VALUES ((SELECT id_pedido FROM pedido WHERE id_loja = 1 ORDER BY id_pedido LIMIT 1), 1, 1, 2, -33.00);

-- ERRO DO BANCO:
-- ERROR:  new row for relation "item_pedido" violates check constraint "ck_item_pedido_valor_unitario"


-- ---------------------------------------------------------------------------------
-- Integridade Referencial (DELETE): Não permitir excluir um Pedido que já possui
-- itens ou divisão de pagamento vinculados.
-- Resultado esperado: O banco deve rejeitar a exclusão por violação de chave estrangeira
--                     (fk_item_pedido_loja / fk_divisao_pagamento_pedido).
-- SQLSTATE esperado: 23001 (restrict_violation).
-- ---------------------------------------------------------------------------------
DELETE FROM pedido
WHERE id_pedido = 1;

-- ERRO DO BANCO:
-- ERROR:  update or delete on table "pedido" violates RESTRICT setting of foreign key constraint "fk_item_pedido_loja" on table "item_pedido"



-- =================================================================================
-- SUBDOMÍNIO: LOGÍSTICA
-- =================================================================================

-- =================================================================================
-- 1. INSERT
-- =================================================================================

-- ---------------------------------------------------------------------------------
-- PK de Rota: identificador único da rota não pode se repetir.
-- Resultado esperado: rejeição pela PK pk_rota (SQLSTATE 23505).
-- ---------------------------------------------------------------------------------
INSERT INTO rota (id_rota, id_entregador) OVERRIDING SYSTEM VALUE
VALUES (1, 1);

-- ERRO DO BANCO:
-- ERROR:  duplicate key value violates unique constraint "pk_rota"
-- DETAIL:  Key (id_rota)=(1) already exists.


-- ---------------------------------------------------------------------------------
-- RN03 / RR05 (Seção 2): associação Pedido-Entrega 1:1 (uq_entrega_pedido).
-- Resultado esperado: rejeição pela UNIQUE uq_entrega_pedido.
-- SQLSTATE esperado: 23505 (unique_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO entrega (id_pedido, previsao_entrega)
VALUES ((SELECT id_pedido FROM entrega ORDER BY id_pedido LIMIT 1), CURRENT_TIMESTAMP);

-- ERRO DO BANCO:
-- ERROR:  duplicate key value violates unique constraint "uq_entrega_pedido"


-- ---------------------------------------------------------------------------------
-- FK rota -> entregador: toda rota deve referenciar um entregador existente.
-- Resultado esperado: rejeição pela FK fk_rota_entregador (SQLSTATE 23503).
-- ---------------------------------------------------------------------------------
INSERT INTO rota (id_entregador)
VALUES (999999);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "rota" violates foreign key constraint "fk_rota_entregador"
-- DETAIL:  Key (id_entregador)=(999999) is not present in table "entregador".


-- =================================================================================
-- 2. UPDATE
-- =================================================================================

-- ---------------------------------------------------------------------------------
-- FK entrega -> pedido: toda entrega deve referenciar um pedido existente.
-- Resultado esperado: rejeição pela FK fk_entrega_pedido (SQLSTATE 23503).
-- ---------------------------------------------------------------------------------
UPDATE entrega
SET id_pedido = 999999
WHERE id_entrega = 1;

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "entrega" violates foreign key constraint "fk_entrega_pedido"
-- DETAIL:  Key (id_pedido)=(999999) is not present in table "pedido".


-- ---------------------------------------------------------------------------------
-- FK entrega -> rota: vínculo preenchido precisa apontar para rota existente.
-- Resultado esperado: rejeição pela FK fk_entrega_rota (SQLSTATE 23503).
-- ---------------------------------------------------------------------------------
UPDATE entrega
SET id_rota = 999999
WHERE id_entrega = 1;

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "entrega" violates foreign key constraint "fk_entrega_rota"
-- DETAIL:  Key (id_rota)=(999999) is not present in table "rota".


-- ---------------------------------------------------------------------------------
-- NOT NULL de previsao_entrega (necessária para identificar atrasos na RN03/RR05).
-- Resultado esperado: rejeição por NOT NULL em entrega.previsao_entrega (SQLSTATE 23502).
-- ---------------------------------------------------------------------------------
UPDATE entrega
SET previsao_entrega = NULL
WHERE id_entrega = 1;

-- ERRO DO BANCO:
-- ERROR:  null value in column "previsao_entrega" of relation "entrega" violates not-null constraint
-- DETAIL:  Failing row contains (1, 3, 10655, entregue, null).


-- ---------------------------------------------------------------------------------
-- Regra complementar: encerramento não pode anteceder a criação da rota.
-- Resultado esperado: rejeição pela CHECK ck_rota_ordem_temporal (SQLSTATE 23514).
-- ---------------------------------------------------------------------------------
UPDATE rota
SET encerrada_em = criada_em - INTERVAL '1 second'
WHERE id_rota = 1;

-- ERRO DO BANCO:
-- ERROR:  new row for relation "rota" violates check constraint "ck_rota_ordem_temporal"
-- DETAIL:  Failing row contains (1, 1, 2026-11-15 02:29:03.255907+00, 2026-11-15 02:29:02.255907+00).


-- ---------------------------------------------------------------------------------
-- RN03 / RR05 (Seção 2): entrega com status diferente de 'aguardando_entregador' exige rota preenchida.
-- Resultado esperado: rejeição pela CHECK ck_entrega_status_rota.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
UPDATE entrega
SET id_rota = NULL
WHERE id_entrega = (SELECT id_entrega FROM entrega WHERE status <> 'aguardando_entregador' ORDER BY id_entrega LIMIT 1);

-- ERRO DO BANCO:
-- ERROR:  new row for relation "entrega" violates check constraint "ck_entrega_status_rota"


-- ---------------------------------------------------------------------------------
-- RN03 / RR05 (Seção 2): entrega 'aguardando_entregador' exige id_rota NULL.
-- Resultado esperado: rejeição pela CHECK ck_entrega_status_rota.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
UPDATE entrega
SET status = 'aguardando_entregador'
WHERE id_entrega = (SELECT id_entrega FROM entrega WHERE id_rota IS NOT NULL ORDER BY id_entrega LIMIT 1);

-- ERRO DO BANCO:
-- ERROR:  new row for relation "entrega" violates check constraint "ck_entrega_status_rota"


-- ---------------------------------------------------------------------------------
-- Domínio de status_entrega (usado pelo fluxo RR06): apenas valores do ENUM.
-- Resultado esperado: rejeição pela enumeração status_entrega (SQLSTATE 22P02).
-- ---------------------------------------------------------------------------------
UPDATE entrega
SET status = 'invalido'
WHERE id_entrega = 1;

-- ERRO DO BANCO:
-- ERROR:  invalid input value for enum status_entrega: "invalido"
-- LINE 2: SET status = 'invalido'


-- =================================================================================
-- 3. DELETE
-- =================================================================================

-- ---------------------------------------------------------------------------------
-- Integridade Referencial (DELETE): excluir uma rota não deve apagar suas entregas
-- (ON DELETE RESTRICT em fk_entrega_rota).
-- Resultado esperado: rejeição pela FK fk_entrega_rota (SQLSTATE 23001).
-- ---------------------------------------------------------------------------------
DELETE FROM rota
WHERE id_rota = 1;

-- ERRO DO BANCO:
-- ERROR:  update or delete on table "rota" violates RESTRICT setting of foreign key constraint "fk_entrega_rota" on table "entrega"
-- DETAIL:  Key (id_rota)=(1) is referenced from table "entrega".



-- =================================================================================
-- SUBDOMÍNIO: AUDITORIA
-- =================================================================================

-- ---------------------------------------------------------------------------------
-- RN04 / RR11 (Seção 2): A chave primária de Historico_Pedido é composta por
--        (id_pedido, status). Cada estado ocorre no máximo uma vez por pedido na
--        trilha cronológica.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a chave primária
--                     pk_historico_pedido (status 'solicitado' já registrado).
-- SQLSTATE esperado: 23505 (unique_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO historico_pedido (id_pedido, status, data_hora)
VALUES (1, 'solicitado', CURRENT_TIMESTAMP);

-- ERRO DO BANCO:
-- ERROR:  duplicate key value violates unique constraint "pk_historico_pedido"
-- DETAIL:  Key (id_pedido, status)=(1, solicitado) already exists.


-- ---------------------------------------------------------------------------------
-- RN04 / RR11 (Seção 2): A chave primária de Historico_Entrega é composta por
--        (id_entrega, status). Cada estado logístico ocorre no máximo uma vez por
--        entrega na trilha cronológica.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a chave primária
--                     pk_historico_entrega (status 'aguardando_entregador' já existe).
-- SQLSTATE esperado: 23505 (unique_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO historico_entrega (id_entrega, status, data_hora)
VALUES (1, 'aguardando_entregador', CURRENT_TIMESTAMP);

-- ERRO DO BANCO:
-- ERROR:  duplicate key value violates unique constraint "pk_historico_entrega"
-- DETAIL:  Key (id_entrega, status)=(1, aguardando_entregador) already exists.


-- ---------------------------------------------------------------------------------
-- RN04 / RR11 (Seção 2): Historico_Pedido.id_pedido referencia Pedido.id_pedido. Todo registro de auditoria comercial deve pertencer a
--        um pedido existente.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a chave estrangeira
--                     fk_historico_pedido_pedido (pedido 999999 não existe).
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO historico_pedido (id_pedido, status, data_hora)
VALUES (999999, 'solicitado', CURRENT_TIMESTAMP);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "historico_pedido" violates foreign key constraint "fk_historico_pedido_pedido"
-- DETAIL:  Key (id_pedido)=(999999) is not present in table "pedido".


-- ---------------------------------------------------------------------------------
-- RN04 / RR11 (Seção 2): Historico_Entrega.id_entrega referencia Entrega.id_entrega. Todo registro de auditoria logística deve pertencer a
--        uma entrega existente.
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a chave estrangeira
--                     fk_historico_entrega_entrega (entrega 999999 não existe).
-- SQLSTATE esperado: 23503 (foreign_key_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO historico_entrega (id_entrega, status, data_hora)
VALUES (999999, 'aguardando_entregador', CURRENT_TIMESTAMP);

-- ERRO DO BANCO:
-- ERROR:  insert or update on table "historico_entrega" violates foreign key constraint "fk_historico_entrega_entrega"
-- DETAIL:  Key (id_entrega)=(999999) is not present in table "entrega".


-- ---------------------------------------------------------------------------------
-- RN08 / RR11 (Seção 2): O carimbo de data e hora (data_hora) de um evento
--        de auditoria comercial não pode ser anterior ao início de operação da
--        plataforma ('2020-01-01 00:00:00+00').
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a check constraint
--                     ck_historico_pedido_data_hora.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO historico_pedido (id_pedido, status, data_hora)
VALUES (1, 'concluido', '1999-12-31 23:59:59+00');

-- ERRO DO BANCO:
-- ERROR:  new row for relation "historico_pedido" violates check constraint "ck_historico_pedido_data_hora"
-- DETAIL:  Failing row contains (1, concluido, 1999-12-31 23:59:59+00).


-- ---------------------------------------------------------------------------------
-- RN08 / RR11 (Seção 2): O carimbo de data e hora (data_hora) de um evento
--        de auditoria logística não pode ser anterior ao início de operação da
--        plataforma ('2020-01-01 00:00:00+00').
-- Resultado esperado: O banco deve rejeitar a inserção, pois viola a check constraint
--                     ck_historico_entrega_data_hora.
-- SQLSTATE esperado: 23514 (check_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO historico_entrega (id_entrega, status, data_hora)
VALUES (1, 'entregue', '1999-12-31 23:59:59+00');

-- ERRO DO BANCO:
-- ERROR:  new row for relation "historico_entrega" violates check constraint "ck_historico_entrega_data_hora"
-- DETAIL:  Failing row contains (1, entregue, 1999-12-31 23:59:59+00).


-- ---------------------------------------------------------------------------------
-- RR06 (Seção 2): O status registrado em Historico_Pedido deve pertencer
--        estritamente aos valores válidos do tipo ENUM status_pedido.
-- Resultado esperado: O banco deve rejeitar a inserção, pois 'cancelado' não faz
--                     parte do domínio status_pedido.
-- SQLSTATE esperado: 22P02 (invalid_text_representation).
-- ---------------------------------------------------------------------------------
INSERT INTO historico_pedido (id_pedido, status, data_hora)
VALUES (1, 'cancelado', CURRENT_TIMESTAMP);

-- ERRO DO BANCO:
-- ERROR:  invalid input value for enum status_pedido: "cancelado"
-- LINE 2: VALUES (1, 'cancelado', CURRENT_TIMESTAMP);


-- ---------------------------------------------------------------------------------
-- RR06 (Seção 2): O status registrado em Historico_Entrega deve pertencer
--        estritamente aos valores válidos do tipo ENUM status_entrega.
-- Resultado esperado: O banco deve rejeitar a inserção, pois 'extraviada' não faz
--                     parte do domínio status_entrega.
-- SQLSTATE esperado: 22P02 (invalid_text_representation).
-- ---------------------------------------------------------------------------------
INSERT INTO historico_entrega (id_entrega, status, data_hora)
VALUES (1, 'extraviada', CURRENT_TIMESTAMP);

-- ERRO DO BANCO:
-- ERROR:  invalid input value for enum status_entrega: "extraviada"
-- LINE 2: VALUES (1, 'extraviada', CURRENT_TIMESTAMP);


-- ---------------------------------------------------------------------------------
-- RN04 / RR11 (Seção 2): Nenhum evento de auditoria pode ser
--        inserido sem o status atingido pelo pedido (NOT NULL).
-- Resultado esperado: O banco deve rejeitar a inserção por violação de restrição
--                     NOT NULL na coluna status de historico_pedido.
-- SQLSTATE esperado: 23502 (not_null_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO historico_pedido (id_pedido, status, data_hora)
VALUES (1, NULL, CURRENT_TIMESTAMP);

-- ERRO DO BANCO:
-- ERROR:  null value in column "status" of relation "historico_pedido" violates not-null constraint
-- DETAIL:  Failing row contains (1, null, ...).


-- ---------------------------------------------------------------------------------
-- RN04 / RR11 (Seção 2): Nenhum evento de auditoria pode ser
--        inserido sem o carimbo cronológico data_hora (NOT NULL).
-- Resultado esperado: O banco deve rejeitar a inserção por violação de restrição
--                     NOT NULL na coluna data_hora de historico_entrega.
-- SQLSTATE esperado: 23502 (not_null_violation).
-- ---------------------------------------------------------------------------------
INSERT INTO historico_entrega (id_entrega, status, data_hora)
VALUES (1, 'entregue', NULL);

-- ERRO DO BANCO:
-- ERROR:  null value in column "data_hora" of relation "historico_entrega" violates not-null constraint
-- DETAIL:  Failing row contains (1, entregue, null).


-- ---------------------------------------------------------------------------------
-- Integridade Referencial (DELETE): Uma entrega que possui eventos na trilha de
--        auditoria não pode ser excluída, preservando o histórico logístico
--        (ON DELETE RESTRICT em fk_historico_entrega_entrega).
-- Resultado esperado: O banco deve rejeitar a exclusão por violação de chave
--                     estrangeira (fk_historico_entrega_entrega).
-- SQLSTATE esperado: 23001 (restrict_violation).
-- ---------------------------------------------------------------------------------
DELETE FROM entrega
WHERE id_entrega = 1;

-- ERRO DO BANCO:
-- ERROR:  update or delete on table "entrega" violates RESTRICT setting of foreign key constraint "fk_historico_entrega_entrega" on table "historico_entrega"
-- DETAIL:  Key (id_entrega)=(1) is referenced from table "historico_entrega".


-- =================================================================================
-- VERIFICAÇÃO POSITIVA DE AÇÕES REFERENCIAIS (ON DELETE CASCADE)
-- Executadas em BEGIN; ... ROLLBACK; para preservar a carga oficial da E4.
-- =================================================================================

-- ---------------------------------------------------------------------------------
-- Ação Referencial (ON DELETE CASCADE em pessoa -> telefone e pessoa_endereco):
-- Ao excluir uma pessoa sem vínculos transacionais (RESTRICT), o SGBD remove
-- automaticamente seus registros dependentes em telefone e pessoa_endereco.
-- Resultado esperado: SELECTs após o DELETE retornam 0 linhas em ambas as tabelas.
-- ---------------------------------------------------------------------------------
BEGIN;

WITH nova_pessoa AS (
    INSERT INTO pessoa (nome, cpf, email)
    VALUES ('Pessoa Teste Cascade', '99999999990', 'cascade.pessoa@exemplo.com')
    RETURNING id_pessoa
),
novo_tel AS (
    INSERT INTO telefone (id_pessoa, numero, tipo)
    SELECT id_pessoa, '32999990000', 'celular' FROM nova_pessoa
)
INSERT INTO pessoa_endereco (id_pessoa, id_endereco, apelido)
SELECT np.id_pessoa, 1, 'Casa' FROM nova_pessoa np;

-- Antes do DELETE: 1 telefone e 1 vínculo de endereço vinculados à pessoa de teste.
SELECT COUNT(*) AS telefones_antes
  FROM telefone t
  JOIN pessoa p ON p.id_pessoa = t.id_pessoa
 WHERE p.cpf = '99999999990';

SELECT COUNT(*) AS enderecos_antes
  FROM pessoa_endereco pe
  JOIN pessoa p ON p.id_pessoa = pe.id_pessoa
 WHERE p.cpf = '99999999990';

DELETE FROM pessoa
 WHERE cpf = '99999999990';

-- Depois do DELETE: 0 telefones e 0 vínculos de endereço (removidos por CASCADE).
SELECT COUNT(*) AS telefones_depois
  FROM telefone
 WHERE numero = '32999990000';

SELECT COUNT(*) AS enderecos_depois
  FROM pessoa_endereco pe
 WHERE NOT EXISTS (SELECT 1 FROM pessoa p WHERE p.id_pessoa = pe.id_pessoa);

ROLLBACK;


-- ---------------------------------------------------------------------------------
-- Ação Referencial (ON DELETE CASCADE em loja -> produto, categoria, produto_categoria):
-- Ao excluir uma loja fechada (sem pedidos na carga), o SGBD remove em cascata
-- todos os seus produtos, categorias e associações produto_categoria.
-- Resultado esperado: SELECT em produto após o DELETE retorna 0 linhas para a loja.
-- ---------------------------------------------------------------------------------
BEGIN;

-- Loja 4 está com status 'fechada' na carga (sem pedidos vinculados).
SELECT COUNT(*) AS produtos_antes
  FROM produto
 WHERE id_loja = 4;

DELETE FROM loja
 WHERE id_loja = 4;

SELECT COUNT(*) AS produtos_depois
  FROM produto
 WHERE id_loja = 4;

ROLLBACK;
