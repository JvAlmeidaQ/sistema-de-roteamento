-- =============================================================================
-- VISÕES — ENTREGA E5 (SEÇÃO 7.1)
-- Pré-requisito: 01_esquema.sql e 02_carga.sql
-- Ordem dos subdomínios: Identidade e Contato -> Catálogo -> Comércio e Finanças -> Logística -> Auditoria
-- (mesma sequência de 01_esquema.sql).
-- =============================================================================

BEGIN;

-- =============================================================================
-- SUBDOMÍNIO: IDENTIDADE E CONTATO
-- =============================================================================

-- Visão 1: "Equipe de atendimento e telas da aplicação que exibem dados de contato"
-- Objetivo: Expõe apenas identificador, nome e e-mail da pessoa, ocultando o CPF (dado sensível). Com permissões restritas à visão, o ator consulta e corrige dados de contato sem acessar o CPF.
-- Atualizável? Justifique: Sim (automaticamente atualizável para UPDATE e DELETE, com restrição para INSERT). A consulta possui exatamente uma tabela no FROM (pessoa), sem junções, DISTINCT, GROUP BY ou agregações, e todas as colunas são referências diretas. UPDATE e DELETE funcionam normalmente respeitando CHECK e UNIQUE; porém, INSERT falha na tabela-base porque a coluna obrigatória cpf (NOT NULL) não integra a visão.
CREATE OR REPLACE VIEW vw_contato_pessoa AS
SELECT p.id_pessoa,
       p.nome,
       p.email
  FROM pessoa p;

-- =============================================================================
-- SUBDOMÍNIO: CATÁLOGO
-- =============================================================================

-- Visão 2: "Aplicação do catálogo / usuário responsável por consultar os produtos disponíveis de uma loja"
-- Objetivo: Expor somente os produtos ativos com suas informações principais, permitindo que a aplicação monte a listagem de produtos disponíveis sem repetir o filtro ativo = TRUE (RF07).
-- Atualizável? Justifique: Sim (automaticamente atualizável). A visão seleciona dados de uma única tabela no FROM (produto), sem junções, GROUP BY, DISTINCT ou agregações. O PostgreSQL permite INSERT, UPDATE e DELETE respeitando as restrições da tabela-base, e a cláusula WITH LOCAL CHECK OPTION impede que uma operação pela visão torne o produto invisível (ex.: alterar ativo para FALSE).
CREATE OR REPLACE VIEW vw_produtos_ativos AS
SELECT id_loja,
       id_produto,
       nome,
       descricao,
       preco,
       ativo
  FROM produto
 WHERE ativo = TRUE
WITH LOCAL CHECK OPTION;

-- =============================================================================
-- SUBDOMÍNIO: COMÉRCIO E FINANÇAS
-- =============================================================================

-- Visão 3: "Lojista e administração financeira da plataforma (painel de faturamento, repasses e reputação por loja)"
-- Objetivo: Consolida por loja a quantidade de pedidos concluídos, o faturamento bruto (valor_total), o total líquido repassado à loja (parcela_loja), o total de comissões de entrega (comissao_entregador), a receita retida pela plataforma (taxa_plataforma) e a média de avaliações recebidas pela loja (RF08, RF09, RF10, RN05, RN06), evitando que o consumidor reescreva múltiplas junções e agregações.
-- Atualizável? Justifique: Não. A definição combina quatro tabelas no FROM (loja, pedido, divisao_pagamento e avaliacao_loja), utiliza GROUP BY e funções de agregação (COUNT, SUM, AVG, COALESCE). Inserções e alterações devem ser feitas nas tabelas-base.
CREATE OR REPLACE VIEW vw_resumo_financeiro_loja AS
SELECT l.id_loja,
       l.nome AS nome_loja,
       COUNT(dp.id_pedido) AS pedidos_concluidos,
       COALESCE(SUM(dp.valor_total), 0.00) AS faturamento_bruto,
       COALESCE(SUM(dp.parcela_loja), 0.00) AS repasse_total_loja,
       COALESCE(SUM(dp.comissao_entregador), 0.00) AS total_comissao_entregadores,
       COALESCE(SUM(dp.taxa_plataforma), 0.00) AS receita_plataforma,
       ROUND(AVG(al.nota), 2) AS media_avaliacao_loja
  FROM loja l
  LEFT JOIN pedido p
         ON p.id_loja = l.id_loja
        AND p.status = 'concluido'
  LEFT JOIN divisao_pagamento dp
         ON dp.id_pedido = p.id_pedido
  LEFT JOIN avaliacao_loja al
         ON al.id_pedido = p.id_pedido
 GROUP BY l.id_loja, l.nome;

-- =============================================================================
-- SUBDOMÍNIO: LOGÍSTICA
-- =============================================================================

-- Visão 4: "Operação / gestor de Logística (painel de acompanhamento de rotas)"
-- Objetivo: Centralizar o painel operacional das rotas com dados do entregador, total de entregas vinculadas, entregas ativas, entregas atrasadas e vagas disponíveis segundo a RN02/RR02 (máximo de duas entregas por rota, inclusive concluídas).
-- Atualizável? Justifique: Não. A definição combina múltiplas tabelas no FROM (rota, entregador, pessoa, entrega), utiliza GROUP BY e funções de agregação (COUNT e COUNT FILTER) além de coluna calculada (CASE para vagas). Escritas devem ser realizadas diretamente nas tabelas-base.
CREATE OR REPLACE VIEW vw_painel_rotas_logistica AS
SELECT r.id_rota,
       r.id_entregador,
       p.nome AS nome_entregador,
       en.tipo_veiculo,
       r.criada_em,
       r.encerrada_em,
       COUNT(e.id_entrega) AS total_entregas,
       COUNT(e.id_entrega) FILTER (
           WHERE e.status IN ('aceita', 'a_caminho')
       ) AS entregas_ativas,
       COUNT(e.id_entrega) FILTER (
           WHERE e.status IN ('aceita', 'a_caminho')
             AND e.previsao_entrega < CURRENT_TIMESTAMP
       ) AS entregas_atrasadas,
       CASE
           WHEN r.encerrada_em IS NULL THEN GREATEST(0, 2 - COUNT(e.id_entrega))
           ELSE 0
       END AS vagas
  FROM rota AS r
INNER JOIN entregador AS en
        ON en.id_pessoa = r.id_entregador
INNER JOIN pessoa AS p
        ON p.id_pessoa = en.id_pessoa
  LEFT JOIN entrega AS e
         ON e.id_rota = r.id_rota
 GROUP BY r.id_rota,
          r.id_entregador,
          p.nome,
          en.tipo_veiculo,
          r.criada_em,
          r.encerrada_em;

-- =============================================================================
-- SUBDOMÍNIO: AUDITORIA
-- =============================================================================

-- Visão 5: "Cliente, Lojista, Entregador e Administração / Auditoria do Sistema"
-- Objetivo: Consolidar, em uma única linha do tempo cronológica, os marcos do ciclo comercial (historico_pedido) e do ciclo logístico (historico_entrega) associados a cada pedido, permitindo consultar o rastreio completo passo a passo sem reescrever junções e uniões entre os dois subdomínios (RF05, RN04).
-- Atualizável? Justifique: Não. A definição utiliza o operador de conjunto UNION ALL, combina múltiplas tabelas no FROM com junções internas (INNER JOIN) e projeta colunas derivadas por literais e conversões de tipo (dominio_evento, status_evento), fazendo com que a view não seja atualizavel. Além disso, pela regra de negócio (RN08, RR11), as tabelas de auditoria são estritamente append-only e imutáveis, devendo ser alimentadas exclusivamente pelos gatilhos de transição de estado.
CREATE OR REPLACE VIEW vw_auditoria_linha_tempo_pedido AS
SELECT p.id_pedido,
       p.id_loja,
       p.id_cliente,
       'COMERCIAL'::VARCHAR(15) AS dominio_evento,
       hp.status::TEXT          AS status_evento,
       hp.data_hora
  FROM historico_pedido hp
INNER JOIN pedido p
        ON p.id_pedido = hp.id_pedido

UNION ALL

SELECT e.id_pedido,
       p.id_loja,
       p.id_cliente,
       'LOGISTICO'::VARCHAR(15) AS dominio_evento,
       he.status::TEXT          AS status_evento,
       he.data_hora
  FROM historico_entrega he
INNER JOIN entrega e
        ON e.id_entrega = he.id_entrega
INNER JOIN pedido p
        ON p.id_pedido = e.id_pedido;

COMMIT;
