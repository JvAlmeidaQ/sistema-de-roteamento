-- =============================================================================
-- ÍNDICES SECUNDÁRIOS — ENTREGA E6 (SEÇÃO 8.1)
-- Pré-requisito: 01_esquema.sql e 02_carga.sql (base consolidada da E4).
-- Ordem dos subdomínios: Identidade e Contato -> Catálogo -> Comércio e Finanças -> Logística -> Auditoria
-- (mesma sequência de 01_esquema.sql).
-- Observação: PKs e UNIQUEs já possuem índices no DDL e não são duplicados.
-- =============================================================================

BEGIN;

-- =============================================================================
-- SUBDOMÍNIO: IDENTIDADE E CONTATO
-- =============================================================================

-- Tabela: pessoa_endereco | Coluna: id_endereco | Tipo: B-tree
-- Benefício: Acelera a busca de moradores por endereço (apoia Consulta 2 e
-- checagem do ON DELETE RESTRICT de fk_pessoa_endereco_endereco), pois a PK
-- composta (id_pessoa, id_endereco) começa por id_pessoa.
CREATE INDEX idx_pessoa_endereco_endereco
    ON pessoa_endereco USING btree (id_endereco);

-- Tabela: pessoa | Coluna: nome | Tipo: B-tree
-- Benefício: Acelera buscas por nome exato ou prefixo no atendimento
-- (suporte às consultas de Identidade e Visão 1).
CREATE INDEX idx_pessoa_nome
    ON pessoa USING btree (nome);

-- Tabela: telefone | Coluna: tipo | Tipo: B-tree
-- Benefício pretendido: Filtragem de telefones por tipo (usado em experimentos.md
-- para demonstrar caso em que o otimizador decide NÃO usar o índice devido à
-- baixa seletividade do valor 'celular').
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
-- Catálogo (catalogo_validar_minimo_uma_categoria) e junções por loja e produto.
CREATE INDEX idx_produto_categoria_loja_prod
    ON produto_categoria USING btree (id_loja, id_produto, id_categoria);


-- =============================================================================
-- SUBDOMÍNIO: COMÉRCIO E FINANÇAS
-- =============================================================================

-- Tabela: pedido | Coluna: valor_total DESC | Tipo: B-tree parcial (status = 'concluido')
-- Benefício: Acelera consultas de ordenação e seleção por maior valor total em
-- pedidos concluídos (avaliado em experimentos.md).
CREATE INDEX idx_pedido_concluido_valor_total
    ON pedido USING btree (valor_total DESC)
    WHERE status = 'concluido';

-- Tabela: pedido | Colunas: (id_loja, forma_pagamento) | Tipo: B-tree parcial (status = 'concluido')
-- Benefício: Acelera a Consulta 6 (divisão relacional de lojas com pedidos
-- concluídos em todas as formas de pagamento) e o resumo financeiro (Visão 3).
CREATE INDEX idx_pedido_concluido_loja_forma
    ON pedido USING btree (id_loja, forma_pagamento)
    WHERE status = 'concluido';

-- Tabela: pedido | Colunas: (forma_pagamento, id_cliente) | Tipo: B-tree parcial (status = 'concluido')
-- Benefício: Acelera consultas de clientes por forma de pagamento em pedidos
-- concluídos.
CREATE INDEX idx_pedido_concluido_cliente_forma
    ON pedido USING btree (forma_pagamento, id_cliente)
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
-- indexando apenas linhas nos estados ativos ('aceita', 'a_caminho').
CREATE INDEX idx_entrega_ativa_previsao_pedido
    ON entrega USING btree (previsao_entrega, id_pedido)
    WHERE status IN ('aceita', 'a_caminho');


-- =============================================================================
-- SUBDOMÍNIO: AUDITORIA
-- =============================================================================

-- Tabela: historico_pedido | Colunas: (status, data_hora) | Tipo: B-tree composto
-- Benefício: Como a PK composta (id_pedido, status) começa por id_pedido, este
-- índice acelera buscas e ordenações temporais filtradas por status (ex.:
-- pedidos 'aceito' ordenados por aceito_em na Consulta 11 e filtros por janela
-- temporal de status = 'concluido' cruzando com pedido em experimentos.md),
-- eliminando Seq Scan e Sort em volume > 200.000 linhas.
CREATE INDEX idx_historico_pedido_status_data_hora
    ON historico_pedido USING btree (status, data_hora);

-- Tabela: historico_entrega | Colunas: (status, data_hora) | Tipo: B-tree composto
-- Benefício: Acelera consultas e relatórios de pontualidade/SLA que filtram
-- eventos logísticos concluídos (status = 'entregue') e comparam ou filtram
-- intervalos em data_hora cruzando com entrega.previsao_entrega e pedido
-- (apoia a Consulta 12 e a Visão 5 — vw_auditoria_linha_tempo_pedido).
CREATE INDEX idx_historico_entrega_status_data_hora
    ON historico_entrega USING btree (status, data_hora);

-- Tabela: pedido | Coluna: data_pedido | Tipo: B-tree
-- Benefício: Acelera filtros e cruzamentos por janela temporal de criação do
-- pedido (pedido.data_pedido) quando correlacionados com os marcos auditados
-- em historico_pedido e historico_entrega para relatórios de tempo de ciclo
-- operacional e SLA (RF10).
CREATE INDEX idx_pedido_data_pedido
    ON pedido USING btree (data_pedido);

COMMIT;