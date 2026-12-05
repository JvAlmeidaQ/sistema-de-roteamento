/**
 * Disciplina: DCC060 (Banco de Dados)
 * Seção de execução ao vivo das consultas da Seção 6 (04_consultas.sql) com parâmetro opcional de loja.
 */
import { useState } from 'react'
import { formatarColunaConsulta, limparNomeLoja } from '@/lib/apresentacao'
import type { ConsultaEstrategicaResponse, LojaCheckout } from '../types/comercio.types'
import { SkeletonBlock } from './SkeletonBlock'
import { formatarCelulaConsulta } from './StatusBadge'

const CONSULTAS_SECAO_6 = [
  { numero: 5, titulo: 'C5 — Produtos > média da loja', suportaLoja: true },
  { numero: 6, titulo: 'C6 — Lojas com todas formas pag.', suportaLoja: true },
  { numero: 7, titulo: 'C7 — Entregues sem avaliação', suportaLoja: true },
  { numero: 8, titulo: 'C8 — Repasse > R$ 15 mil', suportaLoja: true },
  { numero: 9, titulo: 'C9 — Rotas com < 2 entregas', suportaLoja: false },
  { numero: 10, titulo: 'C10 — Entregas ativas atrasadas', suportaLoja: false },
  { numero: 11, titulo: 'C11 — Aceitos sem pagamento', suportaLoja: true },
  { numero: 12, titulo: 'C12 — SLA atraso entrega', suportaLoja: false },
  { numero: 13, titulo: 'C13 — Duração > média loja (CTE)', suportaLoja: true },
]

interface ConsultasEstrategicasSectionProps {
  lojas: LojaCheckout[]
  consultaAtiva: ConsultaEstrategicaResponse | null
  carregando: boolean
  onSelecionarConsulta: (numero: number, idLoja?: number) => void
}

export function ConsultasEstrategicasSection({
  lojas,
  consultaAtiva,
  carregando,
  onSelecionarConsulta,
}: ConsultasEstrategicasSectionProps) {
  const [idLojaParam, setIdLojaParam] = useState<string>('')
  const numeroAtual = consultaAtiva?.numero ?? 6

  const executarComLoja = (numero: number, valorLoja: string) => {
    const idLoja = valorLoja ? Number(valorLoja) : undefined
    onSelecionarConsulta(numero, idLoja)
  }

  return (
    <section className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-4 rounded-2xl border border-surface-bg bg-surface p-4">
        <div className="flex flex-wrap gap-2">
          {CONSULTAS_SECAO_6.map((c) => {
            const ativa = consultaAtiva?.numero === c.numero
            return (
              <button
                key={c.numero}
                type="button"
                aria-pressed={ativa}
                onClick={() => executarComLoja(c.numero, idLojaParam)}
                className={`rounded-full px-3.5 py-1.5 text-xs font-semibold transition-colors ${
                  ativa
                    ? 'bg-brand-lime text-brand-dark'
                    : 'border border-surface-bg bg-surface text-brand-dark hover:border-brand-outline'
                }`}
              >
                {c.titulo}
              </button>
            )
          })}
        </div>

        <div className="flex items-center gap-2">
          <label htmlFor="secao6-loja" className="text-xs font-semibold text-brand-dark">
            Parâmetro Loja:
          </label>
          <select
            id="secao6-loja"
            value={idLojaParam}
            onChange={(e) => {
              setIdLojaParam(e.target.value)
              executarComLoja(numeroAtual, e.target.value)
            }}
            className="rounded-2xl border border-surface-bg bg-surface px-3 py-1.5 text-xs text-brand-dark"
          >
            <option value="">Todas as lojas</option>
            {lojas.map((l) => (
              <option key={l.idLoja} value={l.idLoja}>
                #{l.idLoja} — {limparNomeLoja(l.nome)}
              </option>
            ))}
          </select>
        </div>
      </div>

      {carregando && !consultaAtiva ? (
        <div className="rounded-2xl border border-surface-bg bg-surface p-6">
          <SkeletonBlock linhas={4} label="Executando consulta da Seção 6..." />
        </div>
      ) : consultaAtiva ? (
        <div className="overflow-x-auto rounded-2xl border border-surface-bg bg-surface p-6">
          <div className="flex flex-wrap items-baseline justify-between gap-2">
            <div>
              <h3 className="font-display text-xl font-semibold text-brand-dark">
                {consultaAtiva.titulo}
              </h3>
              <p className="mt-1 text-xs text-text-default">{consultaAtiva.descricao}</p>
            </div>
            <span className="rounded-full bg-surface-bg px-3 py-1 text-xs font-semibold text-brand-dark">
              {consultaAtiva.linhas.length} linha(s) exibida(s)
            </span>
          </div>

          {carregando ? (
            <SkeletonBlock linhas={4} label="Atualizando resultado..." />
          ) : consultaAtiva.linhas.length === 0 ? (
            <p role="status" className="mt-4 text-sm text-text-default">
              Nenhum registro encontrado para esta análise.
            </p>
          ) : (
            <table className="mt-4 w-full border-collapse text-left text-sm">
              <thead>
                <tr className="border-b border-surface-bg text-xs font-semibold uppercase text-text-default">
                  {consultaAtiva.colunas.map((col) => (
                    <th key={col} className="py-2.5 pr-4">
                      {formatarColunaConsulta(col)}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody className="divide-y divide-surface-bg">
                {consultaAtiva.linhas.map((linha, idx) => (
                  <tr key={idx} className="hover:bg-surface-bg/30">
                    {consultaAtiva.colunas.map((col) => (
                      <td key={col} className="py-2.5 pr-4 tabular-nums text-brand-dark">
                        {formatarCelulaConsulta(col, linha[col])}
                      </td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </div>
      ) : null}
    </section>
  )
}
