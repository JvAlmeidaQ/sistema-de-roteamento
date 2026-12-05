/**
 * Disciplinas: DCC060 (Banco de Dados) & DCC061 (Engenharia de Software)
 * Subdomínio: Comércio e Finanças
 */
package br.ufjf.dcc.entregas.features.comercio.repository;

import br.ufjf.dcc.entregas.features.comercio.dto.ConsultaEstrategicaResponse;
import br.ufjf.dcc.entregas.features.comercio.dto.ResumoFinanceiroLojaResponse;
import br.ufjf.dcc.entregas.jooq.enums.StatusPedido;
import org.jooq.Condition;
import org.jooq.DSLContext;
import org.jooq.Field;
import org.jooq.Record;
import org.jooq.Result;
import org.jooq.impl.DSL;
import org.springframework.stereotype.Repository;

import java.math.BigDecimal;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import static br.ufjf.dcc.entregas.jooq.Tables.LOJA;
import static br.ufjf.dcc.entregas.jooq.Tables.PEDIDO;
import static br.ufjf.dcc.entregas.jooq.Tables.VW_RESUMO_FINANCEIRO_LOJA;

@Repository
public class RelatorioComercioRepository {

    private final DSLContext dsl;

    public RelatorioComercioRepository(DSLContext dsl) {
        this.dsl = dsl;
    }

    public List<ResumoFinanceiroLojaResponse> listarResumoFinanceiroLojas(Long idLoja) {
        var query = dsl.selectFrom(VW_RESUMO_FINANCEIRO_LOJA);
        var filtered = idLoja != null
                ? query.where(VW_RESUMO_FINANCEIRO_LOJA.ID_LOJA.eq(idLoja))
                : query;

        return filtered
                .orderBy(VW_RESUMO_FINANCEIRO_LOJA.ID_LOJA.asc())
                .limit(50)
                .fetch(record -> new ResumoFinanceiroLojaResponse(
                        record.getIdLoja(),
                        record.getNomeLoja(),
                        record.getPedidosConcluidos(),
                        record.getFaturamentoBruto(),
                        record.getRepasseTotalLoja(),
                        record.getTotalComissaoEntregadores(),
                        record.getReceitaPlataforma(),
                        record.getMediaAvaliacaoLoja()
                ));
    }

    public AgregadoPedidosLoja calcularAgregadosPedidosLoja(
            Long idLoja,
            StatusPedido status,
            OffsetDateTime dataInicio,
            OffsetDateTime dataFim
    ) {
        List<Condition> conditions = new ArrayList<>();
        conditions.add(PEDIDO.ID_LOJA.eq(idLoja));
        if (status != null) {
            conditions.add(PEDIDO.STATUS.eq(status));
        }
        if (dataInicio != null) {
            conditions.add(PEDIDO.DATA_PEDIDO.greaterOrEqual(dataInicio));
        }
        if (dataFim != null) {
            conditions.add(PEDIDO.DATA_PEDIDO.lessOrEqual(dataFim));
        }

        var row = dsl.select(
                        DSL.count(PEDIDO.ID_PEDIDO),
                        DSL.coalesce(DSL.sum(PEDIDO.VALOR_TOTAL), BigDecimal.ZERO),
                        DSL.coalesce(DSL.avg(PEDIDO.VALOR_TOTAL), BigDecimal.ZERO)
                )
                .from(PEDIDO)
                .where(DSL.and(conditions))
                .fetchOne();

        return new AgregadoPedidosLoja(
                row.value1().longValue(),
                row.value2(),
                row.value3()
        );
    }

    /**
     * Executa consultas da Seção 6 (04_consultas.sql) usando bind parameters (PreparedStatement via jOOQ),
     * sem concatenação de entrada do usuário.
     */
    public ConsultaEstrategicaResponse executarConsultaEstrategica(int numero, Long idLojaEscopo) {
        boolean porLoja = idLojaEscopo != null;
        return switch (numero) {
            case 5 -> executarSql(
                    5,
                    "Consulta 5 — Produtos ativos acima da média da loja",
                    "Subdomínio Catálogo (RF07): produtos ativos com preço superior à média da loja.",
                    porLoja ? """
                    SELECT l.id_loja,
                           l.nome AS nome_loja,
                           p.id_produto,
                           p.nome AS nome_produto,
                           p.preco,
                           (SELECT ROUND(AVG(p2.preco), 2) FROM produto AS p2 WHERE p2.id_loja = p.id_loja) AS media_preco_loja
                      FROM produto AS p
                    INNER JOIN loja AS l ON l.id_loja = p.id_loja
                     WHERE l.id_loja = ?
                       AND p.ativo = TRUE
                       AND p.preco > (SELECT AVG(p2.preco) FROM produto AS p2 WHERE p2.id_loja = p.id_loja)
                     ORDER BY l.id_loja, p.preco DESC
                     LIMIT 100
                    """ : """
                    SELECT l.id_loja,
                           l.nome AS nome_loja,
                           p.id_produto,
                           p.nome AS nome_produto,
                           p.preco,
                           (SELECT ROUND(AVG(p2.preco), 2) FROM produto AS p2 WHERE p2.id_loja = p.id_loja) AS media_preco_loja
                      FROM produto AS p
                    INNER JOIN loja AS l ON l.id_loja = p.id_loja
                     WHERE p.ativo = TRUE
                       AND p.preco > (SELECT AVG(p2.preco) FROM produto AS p2 WHERE p2.id_loja = p.id_loja)
                     ORDER BY l.id_loja, p.preco DESC
                     LIMIT 100
                    """,
                    porLoja ? new Object[]{idLojaEscopo} : new Object[]{}
            );
            case 6 -> executarSql(
                    6,
                    "Consulta 6 — Lojas com pedidos concluídos em todas as formas de pagamento",
                    "Subdomínio Comércio (RF10): divisão relacional com NOT EXISTS duplo.",
                    porLoja ? """
                    SELECT l.id_loja, l.nome, l.cnpj
                      FROM loja l
                     WHERE l.id_loja = ?
                       AND NOT EXISTS (
                               SELECT 1
                                 FROM (SELECT DISTINCT forma_pagamento FROM pedido WHERE status = 'concluido') formas
                                WHERE NOT EXISTS (
                                          SELECT 1 FROM pedido p
                                           WHERE p.id_loja = l.id_loja
                                             AND p.status = 'concluido'
                                             AND p.forma_pagamento = formas.forma_pagamento
                                      )
                           )
                     ORDER BY l.id_loja
                     LIMIT 100
                    """ : """
                    SELECT l.id_loja, l.nome, l.cnpj
                      FROM loja l
                     WHERE NOT EXISTS (
                               SELECT 1
                                 FROM (SELECT DISTINCT forma_pagamento FROM pedido WHERE status = 'concluido') formas
                                WHERE NOT EXISTS (
                                          SELECT 1 FROM pedido p
                                           WHERE p.id_loja = l.id_loja
                                             AND p.status = 'concluido'
                                             AND p.forma_pagamento = formas.forma_pagamento
                                      )
                           )
                     ORDER BY l.id_loja
                     LIMIT 100
                    """,
                    porLoja ? new Object[]{idLojaEscopo} : new Object[]{}
            );
            case 7 -> executarSql(
                    7,
                    "Consulta 7 — Pedidos entregues com avaliação pendente",
                    "Subdomínio Comércio (RF08/RN13): EXCEPT e INTERSECT entre entrega e avaliações.",
                    porLoja ? """
                    SELECT p.id_pedido, p.id_cliente
                      FROM (
                               SELECT e.id_pedido FROM entrega e WHERE e.status = 'entregue'
                               EXCEPT
                               (
                                   SELECT al.id_pedido FROM avaliacao_loja al
                                   INTERSECT
                                   SELECT ae.id_pedido FROM avaliacao_entregador ae
                               )
                           ) pendentes
                    INNER JOIN pedido p ON p.id_pedido = pendentes.id_pedido
                     WHERE p.id_loja = ?
                     ORDER BY p.id_pedido
                     LIMIT 100
                    """ : """
                    SELECT p.id_pedido, p.id_cliente
                      FROM (
                               SELECT e.id_pedido FROM entrega e WHERE e.status = 'entregue'
                               EXCEPT
                               (
                                   SELECT al.id_pedido FROM avaliacao_loja al
                                   INTERSECT
                                   SELECT ae.id_pedido FROM avaliacao_entregador ae
                               )
                           ) pendentes
                    INNER JOIN pedido p ON p.id_pedido = pendentes.id_pedido
                     ORDER BY p.id_pedido
                     LIMIT 100
                    """,
                    porLoja ? new Object[]{idLojaEscopo} : new Object[]{}
            );
            case 8 -> executarSql(
                    8,
                    "Consulta 8 — Lojas com repasse líquido superior a R$ 15.000,00",
                    "Subdomínio Comércio (RN05): agregação com GROUP BY e HAVING.",
                    porLoja ? """
                    SELECT l.id_loja,
                           l.nome,
                           COUNT(dp.id_pedido) AS qtd_pedidos,
                           SUM(dp.parcela_loja) AS repasse_total_loja,
                           ROUND(AVG(dp.valor_total), 2) AS ticket_medio
                      FROM loja l
                    INNER JOIN pedido p ON p.id_loja = l.id_loja
                    INNER JOIN divisao_pagamento dp ON dp.id_pedido = p.id_pedido
                     WHERE l.id_loja = ?
                       AND p.status = 'concluido'
                     GROUP BY l.id_loja, l.nome
                    HAVING SUM(dp.parcela_loja) > 15000.00
                     ORDER BY repasse_total_loja DESC, l.id_loja
                     LIMIT 100
                    """ : """
                    SELECT l.id_loja,
                           l.nome,
                           COUNT(dp.id_pedido) AS qtd_pedidos,
                           SUM(dp.parcela_loja) AS repasse_total_loja,
                           ROUND(AVG(dp.valor_total), 2) AS ticket_medio
                      FROM loja l
                    INNER JOIN pedido p ON p.id_loja = l.id_loja
                    INNER JOIN divisao_pagamento dp ON dp.id_pedido = p.id_pedido
                     WHERE p.status = 'concluido'
                     GROUP BY l.id_loja, l.nome
                    HAVING SUM(dp.parcela_loja) > 15000.00
                     ORDER BY repasse_total_loja DESC, l.id_loja
                     LIMIT 100
                    """,
                    porLoja ? new Object[]{idLojaEscopo} : new Object[]{}
            );
            case 9 -> executarSql(
                    9,
                    "Consulta 9 — Rotas com menos de duas entregas vinculadas",
                    "Subdomínio Logística (RN02/RR02): LEFT JOIN com HAVING para vagas disponíveis.",
                    """
                    SELECT r.id_rota,
                           r.id_entregador,
                           r.encerrada_em,
                           COUNT(e.id_entrega) AS total_entregas,
                           2 - COUNT(e.id_entrega) AS vagas
                      FROM rota AS r
                     LEFT JOIN entrega AS e ON e.id_rota = r.id_rota
                     GROUP BY r.id_rota, r.id_entregador, r.encerrada_em
                    HAVING COUNT(e.id_entrega) < 2
                     ORDER BY r.id_rota
                     LIMIT 100
                    """
            );
            case 10 -> executarSql(
                    10,
                    "Consulta 10 — Entregadores com entregas ativas atrasadas",
                    "Subdomínio Logística (RN03/RR05): semijunção com EXISTS usando índice parcial.",
                    """
                    SELECT en.id_pessoa AS id_entregador,
                           p.nome
                      FROM entregador AS en
                    INNER JOIN pessoa AS p ON p.id_pessoa = en.id_pessoa
                     WHERE EXISTS (
                               SELECT 1
                                 FROM rota AS r
                               INNER JOIN entrega AS e ON e.id_rota = r.id_rota
                                WHERE r.id_entregador = en.id_pessoa
                                  AND e.status IN ('aceita', 'a_caminho')
                                  AND e.previsao_entrega < CURRENT_TIMESTAMP
                           )
                     ORDER BY en.id_pessoa
                     LIMIT 100
                    """
            );
            case 11 -> executarSql(
                    11,
                    "Consulta 11 — Pedidos aceitos sem registro de pagamento",
                    "Subdomínio Auditoria (RF05/RN04): antijunção NOT EXISTS sobre historico_pedido.",
                    porLoja ? """
                    SELECT p.id_pedido,
                           p.id_loja,
                           p.id_cliente,
                           hp_aceito.data_hora AS aceito_em
                      FROM historico_pedido hp_aceito
                    INNER JOIN pedido p ON p.id_pedido = hp_aceito.id_pedido
                     WHERE p.id_loja = ?
                       AND hp_aceito.status = 'aceito'
                       AND NOT EXISTS (
                               SELECT 1
                                 FROM historico_pedido hp_pago
                                WHERE hp_pago.id_pedido = hp_aceito.id_pedido
                                  AND hp_pago.status = 'pago'
                           )
                     ORDER BY hp_aceito.data_hora DESC, p.id_pedido
                     LIMIT 100
                    """ : """
                    SELECT p.id_pedido,
                           p.id_loja,
                           p.id_cliente,
                           hp_aceito.data_hora AS aceito_em
                      FROM historico_pedido hp_aceito
                    INNER JOIN pedido p ON p.id_pedido = hp_aceito.id_pedido
                     WHERE hp_aceito.status = 'aceito'
                       AND NOT EXISTS (
                               SELECT 1
                                 FROM historico_pedido hp_pago
                                WHERE hp_pago.id_pedido = hp_aceito.id_pedido
                                  AND hp_pago.status = 'pago'
                           )
                     ORDER BY hp_aceito.data_hora DESC, p.id_pedido
                     LIMIT 100
                    """,
                    porLoja ? new Object[]{idLojaEscopo} : new Object[]{}
            );
            case 12 -> executarSql(
                    12,
                    "Consulta 12 — Entregas concluídas após a previsão",
                    "Subdomínio Auditoria (RF06/RN04): junção theta sobre historico_entrega e entrega.",
                    """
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
                     ORDER BY atraso_minutos DESC, e.id_entrega
                     LIMIT 100
                    """
            );
            case 13 -> executarSql(
                    13,
                    "Consulta 13 — Pedidos concluídos acima do tempo médio da loja (CTE)",
                    "Subdomínio Auditoria (RF05/RF10/RN04): CTE duracoes_pedidos + subconsulta no FROM.",
                    porLoja ? """
                    WITH duracoes_pedidos AS (
                        SELECT p.id_pedido,
                               p.id_loja,
                               hp_ini.data_hora AS solicitado_em,
                               hp_fim.data_hora AS concluido_em,
                               EXTRACT(EPOCH FROM (hp_fim.data_hora - hp_ini.data_hora)) AS duracao_segundos
                          FROM pedido p
                        INNER JOIN historico_pedido hp_ini
                                ON hp_ini.id_pedido = p.id_pedido
                               AND hp_ini.status = 'solicitado'
                        INNER JOIN historico_pedido hp_fim
                                ON hp_fim.id_pedido = p.id_pedido
                               AND hp_fim.status = 'concluido'
                         WHERE p.id_loja = ?
                    )
                    SELECT dp.id_pedido,
                           dp.id_loja,
                           dp.solicitado_em,
                           dp.concluido_em,
                           ROUND(dp.duracao_segundos / 60.0, 2) AS duracao_total_minutos
                      FROM duracoes_pedidos dp
                    INNER JOIN (
                               SELECT id_loja,
                                      AVG(duracao_segundos) AS media_segundos
                                 FROM duracoes_pedidos
                                GROUP BY id_loja
                           ) ml
                            ON ml.id_loja = dp.id_loja
                     WHERE dp.duracao_segundos > ml.media_segundos
                     ORDER BY duracao_total_minutos DESC, dp.id_pedido
                     LIMIT 100
                    """ : """
                    WITH duracoes_pedidos AS (
                        SELECT p.id_pedido,
                               p.id_loja,
                               hp_ini.data_hora AS solicitado_em,
                               hp_fim.data_hora AS concluido_em,
                               EXTRACT(EPOCH FROM (hp_fim.data_hora - hp_ini.data_hora)) AS duracao_segundos
                          FROM pedido p
                        INNER JOIN historico_pedido hp_ini
                                ON hp_ini.id_pedido = p.id_pedido
                               AND hp_ini.status = 'solicitado'
                        INNER JOIN historico_pedido hp_fim
                                ON hp_fim.id_pedido = p.id_pedido
                               AND hp_fim.status = 'concluido'
                    )
                    SELECT dp.id_pedido,
                           dp.id_loja,
                           dp.solicitado_em,
                           dp.concluido_em,
                           ROUND(dp.duracao_segundos / 60.0, 2) AS duracao_total_minutos
                      FROM duracoes_pedidos dp
                    INNER JOIN (
                               SELECT id_loja,
                                      AVG(duracao_segundos) AS media_segundos
                                 FROM duracoes_pedidos
                                GROUP BY id_loja
                           ) ml
                            ON ml.id_loja = dp.id_loja
                     WHERE dp.duracao_segundos > ml.media_segundos
                     ORDER BY duracao_total_minutos DESC, dp.id_pedido
                     LIMIT 100
                    """,
                    porLoja ? new Object[]{idLojaEscopo} : new Object[]{}
            );
            default -> throw new IllegalArgumentException("Consulta da Seção 6 inválida.");
        };
    }

    private ConsultaEstrategicaResponse executarSql(int numero, String titulo, String descricao, String sql, Object... params) {
        Result<Record> result = params.length > 0 ? dsl.fetch(sql, params) : dsl.fetch(sql);
        List<String> colunas = Arrays.stream(result.fields())
                .map(Field::getName)
                .toList();

        List<Map<String, Object>> linhas = new ArrayList<>(result.size());
        for (Record record : result) {
            Map<String, Object> row = new LinkedHashMap<>();
            for (Field<?> field : result.fields()) {
                row.put(field.getName(), record.get(field));
            }
            linhas.add(row);
        }
        return new ConsultaEstrategicaResponse(numero, titulo, descricao, colunas, linhas);
    }

    public record AgregadoPedidosLoja(
            Long totalPedidos,
            BigDecimal faturamentoTotal,
            BigDecimal ticketMedio
    ) {
    }
}
