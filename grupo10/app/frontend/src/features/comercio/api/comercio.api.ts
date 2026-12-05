/**
 * Disciplina: DCC060 (Banco de Dados)
 * Subdomínio: Comércio e Finanças (Protótipo de 2 telas: Inserção e Consulta Parametrizada)
 */
import axios from 'axios'
import { api } from '@/lib/api'
import type {
  ApiErrorPayload,
  ConsultaEstrategicaResponse,
  EnderecoEntregaCliente,
  LojaCheckout,
  PedidoResponse,
  RelatorioPedidosLoja,
  ResumoFinanceiroLoja,
  UsuarioSessao,
} from '../types/comercio.types'
import type { CriarPedidoFormValues } from '../schemas/comercio.schemas'

export function extrairMensagemErro(err: unknown): string {
  if (axios.isAxiosError(err)) {
    const data = err.response?.data as ApiErrorPayload | undefined
    if (data?.message) {
      const details = data.details?.length ? ` (${data.details.join('; ')})` : ''
      return `${data.message}${details}`
    }
    return 'Não foi possível concluir a solicitação. Tente novamente.'
  }
  if (err instanceof Error) return err.message
  return 'Erro inesperado ao comunicar com o servidor.'
}

export const checkoutApi = {
  listarUsuariosSessao: async () =>
    (await api.get<UsuarioSessao[]>('/comercio/checkout/usuarios')).data,
  listarLojasCheckout: async () =>
    (await api.get<LojaCheckout[]>('/comercio/checkout/lojas')).data,
  listarEnderecosEntregaCliente: async (idCliente: number) =>
    (await api.get<EnderecoEntregaCliente[]>(`/comercio/checkout/clientes/${idCliente}/enderecos`))
      .data,
}

export const pedidosApi = {
  criar: async (payload: CriarPedidoFormValues) =>
    (await api.post<PedidoResponse>('/pedidos', payload)).data,
}

export const financeiroApi = {
  resumoLojas: async (idLoja?: number) =>
    (
      await api.get<ResumoFinanceiroLoja[]>('/comercio/lojas/resumo-financeiro', {
        params: idLoja ? { idLoja } : undefined,
      })
    ).data,

  relatorioLoja: async (
    idLoja: number,
    params?: { status?: string; dataInicio?: string; dataFim?: string; limit?: number },
  ) => (await api.get<RelatorioPedidosLoja>(`/comercio/lojas/${idLoja}/relatorio`, { params })).data,

  consultaEstrategica: async (numero: number, idLoja?: number) =>
    (
      await api.get<ConsultaEstrategicaResponse>(`/comercio/consultas/${numero}`, {
        params: idLoja ? { idLoja } : undefined,
      })
    ).data,
}
