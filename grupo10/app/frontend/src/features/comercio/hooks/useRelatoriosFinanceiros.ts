/**
 * Disciplina: DCC060 (Banco de Dados)
 * Subdomínio: Comércio e Finanças — Hook da Tela 2 (Consultas Parametrizadas e Seção 6)
 */
import { useCallback, useEffect, useState } from 'react'
import { checkoutApi, extrairMensagemErro, financeiroApi } from '../api/comercio.api'
import type {
  ConsultaEstrategicaResponse,
  LojaCheckout,
  RelatorioPedidosLoja,
  ResumoFinanceiroLoja,
} from '../types/comercio.types'

export function useRelatoriosFinanceiros() {
  const [resumoLojas, setResumoLojas] = useState<ResumoFinanceiroLoja[]>([])
  const [lojas, setLojas] = useState<LojaCheckout[]>([])
  const [relatorio, setRelatorio] = useState<RelatorioPedidosLoja | null>(null)
  const [consultaAtiva, setConsultaAtiva] = useState<ConsultaEstrategicaResponse | null>(null)
  const [carregando, setCarregando] = useState(false)
  const [erro, setErro] = useState<string | null>(null)

  useEffect(() => {
    let ativo = true
    setCarregando(true)
    setErro(null)

    Promise.all([
      financeiroApi.resumoLojas(),
      checkoutApi.listarLojasCheckout(),
    ])
      .then(([resumo, listaLojas]) => {
        if (!ativo) return
        setResumoLojas(resumo)
        setLojas(listaLojas)
      })
      .catch((e) => {
        if (ativo) setErro(extrairMensagemErro(e))
      })
      .finally(() => {
        if (ativo) setCarregando(false)
      })

    return () => {
      ativo = false
    }
  }, [])

  const buscarRelatorioParametrizado = useCallback(async (
    idLoja: number,
    filtros: { status?: string; dataInicio?: string; dataFim?: string; limit?: number },
  ) => {
    setErro(null)
    setCarregando(true)
    try {
      const data = await financeiroApi.relatorioLoja(idLoja, {
        status: filtros.status || undefined,
        dataInicio: filtros.dataInicio ? `${filtros.dataInicio}T00:00:00Z` : undefined,
        dataFim: filtros.dataFim ? `${filtros.dataFim}T23:59:59Z` : undefined,
        limit: filtros.limit ?? 25,
      })
      setRelatorio(data)
    } catch (e) {
      setErro(extrairMensagemErro(e))
    } finally {
      setCarregando(false)
    }
  }, [])

  const carregarConsulta = useCallback(async (numero: number, idLoja?: number) => {
    setErro(null)
    setCarregando(true)
    try {
      const resp = await financeiroApi.consultaEstrategica(numero, idLoja)
      setConsultaAtiva(resp)
    } catch (e) {
      setErro(extrairMensagemErro(e))
    } finally {
      setCarregando(false)
    }
  }, [])

  return {
    resumoLojas,
    lojas,
    relatorio,
    consultaAtiva,
    carregando,
    erro,
    buscarRelatorioParametrizado,
    carregarConsulta,
  }
}
