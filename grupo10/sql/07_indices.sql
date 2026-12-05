-- =============================================================================
-- ÍNDICES SECUNDÁRIOS — ENTREGA E6 (SEÇÃO 8.1)
-- Pré-requisito: 01_esquema.sql e 02_carga.sql (base consolidada da E4).
-- Ordem dos subdomínios: Identidade e Contato -> Catálogo -> Comércio e Finanças
-- -> Logística -> Auditoria (mesma sequência de 01_esquema.sql).
-- Observação: PKs e UNIQUEs já possuem índices no DDL e não são duplicados.
-- =============================================================================

BEGIN;

-- =============================================================================
-- SUBDOMÍNIO: IDENTIDADE E CONTATO
-- =============================================================================

-- Tabela: pessoa_endereco | Coluna: id_endereco | Tipo: B-tree
-- Benefício: Acelera a busca de moradores por endereço (Consulta 2) e a
-- checagem do ON DELETE RESTRICT de fk_pessoa_endereco_endereco, pois a PK
-- composta (id_pessoa, id_endereco) começa por id_pessoa.
CREATE INDEX idx_pessoa_endereco_endereco
    ON pessoa_endereco USING btree (id_endereco);

-- Tabela: telefone | Coluna: tipo | Tipo: B-tree
-- Benefício pretendido: Filtragem de telefones por tipo (mantido para o
-- experimento em experimentos.md que demonstra caso em que o otimizador decide
-- NÃO usar o índice devido à baixa seletividade do valor 'celular').
CREATE INDEX idx_telefone_tipo
    ON telefone USING btree (tipo);


-- =============================================================================
-- SUBDOMÍNIO: CATÁLOGO
-- =============================================================================

-- Tabela: produto | Colunas: (id_loja, preco) INCLUDE (ativo, nome) | Tipo: B-tree
-- Benefício: Acelera a subconsulta correlacionada AVG(preco) por loja na
-- Consulta 5 via Index Only Scan.
CREATE INDEX idx_produto_loja_preco
    ON produto USING btree (id_loja, preco)
    INCLUDE (ativo, nome);

-- Tabela: produto | Colunas: (id_loja, preco) INCLUDE (id_produto, nome) | Tipo: B-tree parcial (ativo = TRUE)
-- Benefício: Acelera consultas sobre produtos ativos da loja (Consulta 5 e
-- Visão 2 — vw_produtos_ativos) sem percorrer produtos inativos.
CREATE INDEX idx_produto_ativos_loja_preco
    ON produto USING btree (id_loja, preco)
    INCLUDE (id_produto, nome)
    WHERE ativo = TRUE;

-- Tabela: produto_categoria | Colunas: (id_loja, id_produto, id_categoria) | Tipo: B-tree composto
-- Benefício: Como a PK de produto_categoria é (id_produto, id_categoria), este
-- índice com id_loja na liderança acelera a verificação dos gatilhos de
-- Catálogo (catalogo_validar_minimo_uma_categoria).
CREATE INDEX idx_produto_categoria_loja_prod
    ON produto_categoria USING btree (id_loja, id_produto, id_categoria);


-- =============================================================================
-- SUBDOMÍNIO: COMÉRCIO E FINANÇAS
-- =============================================================================

-- Tabela: pedido | Colunas: (id_loja, forma_pagamento) | Tipo: B-tree parcial (status = 'concluido')
-- Benefício: Acelera a Consulta 6 (divisão relacional de lojas com pedidos
-- concluídos em todas as formas de pagamento) e a Visão 3
-- (vw_resumo_financeiro_loja).
CREATE INDEX idx_pedido_concluido_loja_forma
    ON pedido USING btree (id_loja, forma_pagamento)
    WHERE status = 'concluido';


-- =============================================================================
-- SUBDOMÍNIO: LOGÍSTICA
-- =============================================================================

-- Tabela: entrega | Coluna: id_rota | Tipo: B-tree
-- Benefício: Acelera a contagem de vínculos por rota (RN02/RR02), a Consulta 9
-- e a Visão 4 (vw_painel_rotas_logistica).
CREATE INDEX idx_entrega_rota
    ON entrega USING btree (id_rota);

-- Tabela: rota | Coluna: id_entregador | Tipo: B-tree
-- Benefício: Acelera a associação de rotas ao entregador na Consulta 10 e na
-- Visão 4 (vw_painel_rotas_logistica).
CREATE INDEX idx_rota_entregador
    ON rota USING btree (id_entregador);

-- Tabela: entrega | Colunas: (previsao_entrega, id_pedido) | Tipo: B-tree parcial
-- Benefício: Atende a Consulta 10 (entregadores com entregas ativas atrasadas)
-- e a Visão 4 indexando apenas linhas nos estados ativos ('aceita', 'a_caminho').
CREATE INDEX idx_entrega_ativa_previsao_pedido
    ON entrega USING btree (previsao_entrega, id_pedido)
    WHERE status IN ('aceita', 'a_caminho');


-- =============================================================================
-- SUBDOMÍNIO: AUDITORIA
-- =============================================================================

-- Tabela: historico_pedido | Colunas: (status, data_hora) | Tipo: B-tree composto
-- Benefício: Como a PK composta (id_pedido, status) começa por id_pedido, este
-- índice acelera buscas filtradas por status (Consulta 11 e Consulta 13),
-- eliminando Seq Scan em volume de 656.757 linhas.
CREATE INDEX idx_historico_pedido_status_data_hora
    ON historico_pedido USING btree (status, data_hora);

-- Tabela: historico_entrega | Colunas: (status, data_hora) | Tipo: B-tree composto
-- Benefício: Acelera consultas de SLA que filtram eventos logísticos
-- concluídos (status = 'entregue') em historico_entrega (Consulta 12 e
-- Visão 5 — vw_auditoria_linha_tempo_pedido).
CREATE INDEX idx_historico_entrega_status_data_hora
    ON historico_entrega USING btree (status, data_hora);

COMMIT;
