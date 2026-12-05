/**
 * Disciplina: DCC060 (Banco de Dados)
 * Protótipo de Entrega E6: estritamente 2 telas funcionais
 *   1. /           -> Tela de Inserção (Novo Pedido em pedido + item_pedido)
 *   2. /relatorios -> Tela de Consulta Parametrizada (filtros + Seção 6 + Visão)
 */
import { Navigate, Route, Routes } from 'react-router-dom'
import { NavbarComercio } from '@/features/comercio/components/NavbarComercio'
import { NovoPedidoPage } from '@/features/comercio/components/NovoPedidoPage'
import { RelatoriosFinanceirosPage } from '@/features/comercio/components/RelatoriosFinanceirosPage'

export function AppRoutes() {
  return (
    <div className="min-h-screen bg-surface-bg">
      <NavbarComercio />
      <main className="mx-auto max-w-7xl px-4 py-6 sm:px-6">
        <Routes>
          <Route path="/" element={<NovoPedidoPage />} />
          <Route path="/relatorios" element={<RelatoriosFinanceirosPage />} />
          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </main>
    </div>
  )
}
