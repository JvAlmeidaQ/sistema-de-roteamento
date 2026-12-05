/**
 * Disciplinas: DCC060 (Banco de Dados) & DCC061 (Engenharia de Software)
 * Contexto simplificado do protótipo de 2 telas (BD): mantém a seleção do cliente para inserção de pedidos.
 */
import { createContext, useCallback, useContext, useEffect, useState, type ReactNode } from 'react'
import { checkoutApi } from '@/features/comercio/api/comercio.api'
import type { UsuarioSessao } from '@/features/comercio/types/comercio.types'

interface SessaoUsuarioContextValue {
  clientes: UsuarioSessao[]
  usuarioAtual: UsuarioSessao | null
  selecionarCliente: (idPessoa: number) => void
  carregandoUsuarios: boolean
  erroUsuarios: string | null
}

const SessaoUsuarioContext = createContext<SessaoUsuarioContextValue | null>(null)

export function SessaoUsuarioProvider({ children }: { children: ReactNode }) {
  const [clientes, setClientes] = useState<UsuarioSessao[]>([])
  const [usuarioAtual, setUsuarioAtual] = useState<UsuarioSessao | null>(null)
  const [carregandoUsuarios, setCarregandoUsuarios] = useState(true)
  const [erroUsuarios, setErroUsuarios] = useState<string | null>(null)

  const aplicarCliente = useCallback((cliente: UsuarioSessao | null) => {
    if (cliente) {
      sessionStorage.setItem('userId', String(cliente.idPessoa))
      sessionStorage.setItem('activeRole', 'cliente')
    } else {
      sessionStorage.removeItem('userId')
      sessionStorage.removeItem('activeRole')
    }
    setUsuarioAtual(cliente)
  }, [])

  useEffect(() => {
    let ativo = true
    checkoutApi
      .listarUsuariosSessao()
      .then((lista) => {
        if (!ativo) return
        const apenasClientes = lista.filter((u) => u.perfilCliente)
        setClientes(apenasClientes)
        const salvoId = sessionStorage.getItem('userId')
        const selecionado =
          apenasClientes.find((u) => String(u.idPessoa) === salvoId) ?? apenasClientes[0] ?? null
        aplicarCliente(selecionado)
      })
      .catch(() => {
        if (ativo) setErroUsuarios('Não foi possível carregar os clientes cadastrados.')
      })
      .finally(() => {
        if (ativo) setCarregandoUsuarios(false)
      })

    return () => {
      ativo = false
    }
  }, [aplicarCliente])

  const selecionarCliente = useCallback(
    (idPessoa: number) => {
      const encontrado = clientes.find((c) => c.idPessoa === idPessoa) ?? null
      if (encontrado) aplicarCliente(encontrado)
    },
    [clientes, aplicarCliente],
  )

  return (
    <SessaoUsuarioContext.Provider
      value={{
        clientes,
        usuarioAtual,
        selecionarCliente,
        carregandoUsuarios,
        erroUsuarios,
      }}
    >
      {children}
    </SessaoUsuarioContext.Provider>
  )
}

export function useSessaoUsuario() {
  const ctx = useContext(SessaoUsuarioContext)
  if (!ctx) throw new Error('useSessaoUsuario deve ser usado dentro de SessaoUsuarioProvider')
  return ctx
}
