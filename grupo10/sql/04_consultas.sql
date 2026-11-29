-- =============================================================================
-- CONSULTAS SQL — ENTREGA E5 (SEÇÃO 6)
-- Pré-requisito: 01_esquema.sql e 02_carga.sql
-- Ordem dos subdomínios: Identidade e Contato -> Catálogo -> Comércio e Finanças -> Logística -> Auditoria
-- (mesma sequência de 01_esquema.sql).
-- =============================================================================

-- =============================================================================
-- SUBDOMÍNIO: IDENTIDADE E CONTATO
-- =============================================================================

-- Consulta 1: "Quais são todos os clientes, com o logradouro e o número do seu endereço atual, incluindo os que ainda não escolheram um endereço?"
-- Ator: Atendimento / Operação.
-- Tabelas: cliente, pessoa, endereco.
SELECT c.id_pessoa,
       p.nome,
       e.logradouro,
       e.numero
  FROM cliente c
INNER JOIN pessoa p
        ON p.id_pessoa = c.id_pessoa
 LEFT JOIN endereco e
        ON e.id_endereco = c.id_endereco_atual
 ORDER BY c.id_pessoa;

-- Consulta 2: "Quais endereços são compartilhados por mais de uma pessoa, e quantas pessoas estão vinculadas a cada um deles?"
-- Ator: Análise de dados / Suporte.
-- Tabelas: endereco, pessoa_endereco.
SELECT e.id_endereco,
       e.logradouro,
       e.numero,
       e.bairro,
       COUNT(*) AS moradores
  FROM endereco e
INNER JOIN pessoa_endereco pe
        ON pe.id_endereco = e.id_endereco
 GROUP BY e.id_endereco, e.logradouro, e.numero, e.bairro
HAVING COUNT(*) > 1
 ORDER BY e.id_endereco;

-- Consulta 3: "Quais são os entregadores cadastrados (nome, e-mail e tipo de veículo)?"
-- Ator: Operação logística / Administração.
-- Tabelas: pessoa, entregador.

-- Forma 1 — INNER JOIN ... ON
SELECT p.id_pessoa,
       p.nome,
       p.email,
       e.tipo_veiculo
  FROM pessoa p
INNER JOIN entregador e
        ON e.id_pessoa = p.id_pessoa
 ORDER BY p.id_pessoa;

-- Forma 2 — INNER JOIN ... USING
SELECT id_pessoa,
       p.nome,
       p.email,
       e.tipo_veiculo
  FROM pessoa p
INNER JOIN entregador e
     USING (id_pessoa)
 ORDER BY id_pessoa;

-- Forma 3 — NATURAL JOIN
SELECT id_pessoa,
       nome,
       email,
       tipo_veiculo
  FROM pessoa
NATURAL JOIN entregador
 ORDER BY id_pessoa;

-- Forma 4 — Produto cartesiano + seleção (FROM com vírgula e condição no WHERE)
SELECT p.id_pessoa,
       p.nome,
       p.email,
       e.tipo_veiculo
  FROM pessoa p,
       entregador e
 WHERE p.id_pessoa = e.id_pessoa
 ORDER BY p.id_pessoa;

-- =============================================================================
-- SUBDOMÍNIO: CATÁLOGO
-- =============================================================================

-- Consulta 4: "Quais lojas possuem produtos cadastrados e quais ainda não possuem nenhum produto? Mostrar loja e produto, quando houver."
-- Ator: Suporte (RF07).
-- Tabelas: produto, loja.
SELECT l.id_loja,
       l.nome AS nome_loja,
       p.id_produto,
       p.nome AS nome_produto
  FROM produto AS p
 RIGHT JOIN loja AS l
         ON l.id_loja = p.id_loja
 ORDER BY l.id_loja, p.id_produto;

-- Consulta 5: "Quais produtos ativos possuem preço acima da média dos preços dos produtos da mesma loja? Mostrar loja, produto, preço e média."
-- Ator: Lojista (RF07).
-- Tabelas: produto, loja.
SELECT l.id_loja,
       l.nome AS nome_loja,
       p.id_produto,
       p.nome AS nome_produto,
       p.preco,
       (
           SELECT ROUND(AVG(p2.preco), 2)
             FROM produto AS p2
            WHERE p2.id_loja = p.id_loja
       ) AS media_preco_loja
  FROM produto AS p
INNER JOIN loja AS l
        ON l.id_loja = p.id_loja
 WHERE p.ativo = TRUE
   AND p.preco > (
           SELECT AVG(p2.preco)
             FROM produto AS p2
            WHERE p2.id_loja = p.id_loja
       )
 ORDER BY l.id_loja, p.preco DESC;

-- =============================================================================
-- SUBDOMÍNIO: COMÉRCIO E FINANÇAS
-- =============================================================================

-- Consulta 6: "Quais lojas (nome e CNPJ) já tiveram pedidos concluídos com todas as formas de pagamento usadas na plataforma?"
-- Ator: Administração financeira / Comercial (Consulta 8 da E3, RF10).
-- Tabelas: loja, pedido.
SELECT l.id_loja,
       l.nome,
       l.cnpj
  FROM loja l
 WHERE NOT EXISTS (
           SELECT 1
             FROM (SELECT DISTINCT forma_pagamento
                     FROM pedido
                    WHERE status = 'concluido') formas
            WHERE NOT EXISTS (
                      SELECT 1
                        FROM pedido p
                       WHERE p.id_loja = l.id_loja
                         AND p.status = 'concluido'
                         AND p.forma_pagamento = formas.forma_pagamento
                  )
       )
 ORDER BY l.id_loja;

-- Consulta 7: "Quais pedidos já foram entregues, mas ainda não receberam a avaliação da loja, do entregador ou de ambos? Mostrar o identificador do pedido e do cliente."
-- Ator: Pós-venda (Consulta 11 da E3, RF08/RN13).
-- Tabelas: entrega, avaliacao_loja, avaliacao_entregador, pedido.
SELECT p.id_pedido,
       p.id_cliente
  FROM (
           SELECT e.id_pedido
             FROM entrega e
            WHERE e.status = 'entregue'
           EXCEPT
           (
               SELECT al.id_pedido FROM avaliacao_loja al
               INTERSECT
               SELECT ae.id_pedido FROM avaliacao_entregador ae
           )
       ) pendentes
INNER JOIN pedido p
        ON p.id_pedido = pendentes.id_pedido
 ORDER BY p.id_pedido;

-- Consulta 8: "Quais lojas acumularam repasse líquido total (soma de parcela_loja nas divisões de pagamento) superior a R$ 15.000,00 em pedidos concluídos, e qual a quantidade de pedidos e o ticket médio de cada uma?"
-- Ator: Lojista (RN05).
-- Tabelas: loja, pedido, divisao_pagamento.
SELECT l.id_loja,
       l.nome,
       COUNT(dp.id_pedido) AS qtd_pedidos,
       SUM(dp.parcela_loja) AS repasse_total_loja,
       ROUND(AVG(dp.valor_total), 2) AS ticket_medio
  FROM loja l
INNER JOIN pedido p
        ON p.id_loja = l.id_loja
INNER JOIN divisao_pagamento dp
        ON dp.id_pedido = p.id_pedido
 WHERE p.status = 'concluido'
 GROUP BY l.id_loja, l.nome
HAVING SUM(dp.parcela_loja) > 15000.00
 ORDER BY repasse_total_loja DESC, l.id_loja;

-- =============================================================================
-- SUBDOMÍNIO: LOGÍSTICA
-- =============================================================================

-- Consulta 9: "Quais rotas possuem menos de duas entregas vinculadas?"
-- Ator: Operação logística (RN02/RR02).
-- Tabelas: rota, entrega.
SELECT r.id_rota,
       r.id_entregador,
       r.encerrada_em,
       COUNT(e.id_entrega) AS total_entregas,
       2 - COUNT(e.id_entrega) AS vagas
  FROM rota AS r
 LEFT JOIN entrega AS e
        ON e.id_rota = r.id_rota
 GROUP BY r.id_rota, r.id_entregador, r.encerrada_em
HAVING COUNT(e.id_entrega) < 2
 ORDER BY r.id_rota;

-- Consulta 10: "Quais entregadores têm entregas ativas atrasadas?"
-- Ator: Operação logística (apoio à RN03/RR05).
-- Tabelas: entregador, pessoa, rota, entrega.
SELECT en.id_pessoa AS id_entregador,
       p.nome
  FROM entregador AS en
INNER JOIN pessoa AS p
        ON p.id_pessoa = en.id_pessoa
 WHERE EXISTS (
           SELECT 1
             FROM rota AS r
           INNER JOIN entrega AS e
                   ON e.id_rota = r.id_rota
            WHERE r.id_entregador = en.id_pessoa
              AND e.status IN ('aceita', 'a_caminho')
              AND e.previsao_entrega < CURRENT_TIMESTAMP
       )
 ORDER BY en.id_pessoa;

-- =============================================================================
-- SUBDOMÍNIO: AUDITORIA
-- =============================================================================

-- Consulta 11: "Quais pedidos foram aceitos pela loja, mas ainda não têm registro de pagamento? Mostrar pedido, loja e cliente."
-- Ator: Operação / Administração financeira (Consulta 16 da E3, RF05/RN04).
-- Tabelas: historico_pedido, pedido.
SELECT p.id_pedido,
       p.id_loja,
       p.id_cliente,
       hp_aceito.data_hora AS aceito_em
  FROM historico_pedido hp_aceito
INNER JOIN pedido p
        ON p.id_pedido = hp_aceito.id_pedido
 WHERE hp_aceito.status = 'aceito'
   AND NOT EXISTS (
           SELECT 1
             FROM historico_pedido hp_pago
            WHERE hp_pago.id_pedido = hp_aceito.id_pedido
              AND hp_pago.status = 'pago'
       )
 ORDER BY hp_aceito.data_hora DESC, p.id_pedido;

-- Consulta 12: "Quais entregas foram concluídas depois da previsão de entrega? Mostrar entrega, pedido, previsão e data real de entrega."
-- Ator: Operação logística (Consulta 17 da E3, RF06/RN04).
-- Tabelas: historico_entrega, entrega.
SELECT e.id_entrega,
       e.id_pedido,
       e.previsao_entrega,
       he.data_hora AS data_entrega,
       ROUND(EXTRACT(EPOCH FROM (he.data_hora - e.previsao_entrega)) / 60.0, 2) AS atraso_minutos
  FROM historico_entrega he
INNER JOIN entrega e
        ON e.id_entrega = he.id_entrega
       AND he.data_hora > e.previsao_entrega
 WHERE he.status = 'entregue'
 ORDER BY atraso_minutos DESC, e.id_entrega;

-- Consulta 13: "Quais pedidos concluídos tiveram tempo total entre 'solicitado' e 'concluido' superior ao tempo médio de conclusão dos pedidos da mesma loja?"
-- Ator: Administração (RF05/RF10/RN04).
-- Tabelas: pedido, historico_pedido.
SELECT p.id_pedido,
       p.id_loja,
       hp_ini.data_hora AS solicitado_em,
       hp_fim.data_hora AS concluido_em,
       ROUND(EXTRACT(EPOCH FROM (hp_fim.data_hora - hp_ini.data_hora)) / 60.0, 2) AS duracao_total_minutos
  FROM pedido p
INNER JOIN historico_pedido hp_ini
        ON hp_ini.id_pedido = p.id_pedido
       AND hp_ini.status = 'solicitado'
INNER JOIN historico_pedido hp_fim
        ON hp_fim.id_pedido = p.id_pedido
       AND hp_fim.status = 'concluido'
 WHERE EXTRACT(EPOCH FROM (hp_fim.data_hora - hp_ini.data_hora)) > (
           SELECT AVG(EXTRACT(EPOCH FROM (hp2_fim.data_hora - hp2_ini.data_hora)))
             FROM pedido p2
           INNER JOIN historico_pedido hp2_ini
                   ON hp2_ini.id_pedido = p2.id_pedido
                  AND hp2_ini.status = 'solicitado'
           INNER JOIN historico_pedido hp2_fim
                   ON hp2_fim.id_pedido = p2.id_pedido
                  AND hp2_fim.status = 'concluido'
            WHERE p2.id_loja = p.id_loja
       )
 ORDER BY duracao_total_minutos DESC, p.id_pedido;
