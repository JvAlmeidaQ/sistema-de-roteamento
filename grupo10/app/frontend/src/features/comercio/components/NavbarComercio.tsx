/**
 * Disciplina: DCC060 (Banco de Dados)
 * Barra de navegação do protótipo de 2 telas (Inserção e Consulta Parametrizada).
 */
import { User } from 'lucide-react'
import { Link, NavLink } from 'react-router-dom'
import { useSessaoUsuario } from '@/context/SessaoUsuarioContext'

const linkClass = ({ isActive }: { isActive: boolean }) =>
  `rounded-full px-4 py-1.5 text-xs font-semibold transition-colors ${
    isActive
      ? 'bg-brand-lime text-brand-dark'
      : 'text-white/90 hover:bg-white/10 hover:text-white'
  }`

export function NavbarComercio() {
  const { clientes, usuarioAtual, selecionarCliente } = useSessaoUsuario()

  return (
    <header className="sticky top-0 z-20 border-b border-brand-dark/15 bg-brand-dark text-white">
      <div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-3 px-4 py-3 sm:px-6">
        <Link to="/" className="flex items-center gap-2.5">
          <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-brand-lime font-display text-lg font-bold text-brand-dark">
            RE
          </div>
          <div>
            <p className="font-display text-base font-semibold leading-tight text-white">
              Roteamento de Entregas
            </p>
            <p className="text-[11px] font-medium text-brand-lime">Protótipo BD — E6</p>
          </div>
        </Link>

        <nav className="flex flex-wrap items-center gap-2" aria-label="Navegação das 2 telas">
          <NavLink to="/" end className={linkClass}>
            1. Inserção (Novo Pedido)
          </NavLink>
          <NavLink to="/relatorios" className={linkClass}>
            2. Consulta Parametrizada & Seção 6
          </NavLink>
        </nav>

        {clientes.length > 0 && (
          <div className="flex items-center gap-2">
            <User className="h-3.5 w-3.5 text-brand-lime" aria-hidden="true" />
            <label htmlFor="seletor-cliente" className="text-xs font-semibold text-white/80">
              Cliente ativo:
            </label>
            <select
              id="seletor-cliente"
              value={usuarioAtual?.idPessoa ?? ''}
              onChange={(e) => selecionarCliente(Number(e.target.value))}
              className="max-w-52 rounded-full border border-white/20 bg-white/10 px-3 py-1.5 text-xs font-semibold text-white outline-none focus:border-brand-lime"
            >
              {clientes.map((c) => (
                <option key={c.idPessoa} value={c.idPessoa} className="bg-brand-dark text-white">
                  #{c.idPessoa} — {c.nome}
                </option>
              ))}
            </select>
          </div>
        )}
      </div>
    </header>
  )
}
