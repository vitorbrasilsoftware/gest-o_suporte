-- ════════════════════════════════════════════════════════════════════════════
-- Gestão Suporte — Atualizações: técnico cadastra
-- O técnico passa a cadastrar atualizações (uma ou várias de uma vez),
-- sempre atribuídas a ele mesmo e só para clientes já cadastrados. Se o
-- cliente não existe, ele pede a um administrador para cadastrá-lo.
-- Editar e excluir continuam só do admin; o técnico segue só confirmando
-- ("Realizado") as dele. A regra "um cliente, um técnico" continua valendo.
--
-- Execute no Supabase: Dashboard → SQL Editor → New query.
-- Idempotente. O atualizacoes.sql já cria desta forma; este script serve para
-- aplicar a mudança sem rodá-lo inteiro.
-- ════════════════════════════════════════════════════════════════════════════

drop policy if exists "escrita_insert" on public.atualizacoes;
create policy "escrita_insert" on public.atualizacoes for insert to authenticated
  with check (public.papel_atual() = 'admin'
    or (public.papel_atual() = 'tecnico' and public.atualizacao_do_usuario(tecnico)));

-- ── Técnico só cadastra para cliente cadastrado ─────────────────────────────
-- O técnico não cadastra cliente pela tela de atualizações: se o cliente não
-- existe em public.clientes, ele pede ao administrador para cadastrá-lo.
create or replace function public.atualizacoes_cliente_cadastrado()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if public.papel_atual() = 'admin' then
    return new;
  end if;
  if not exists (select 1 from public.clientes c where lower(trim(c.nome)) = lower(trim(new.cliente))) then
    raise exception 'O cliente "%" não está cadastrado. Peça a um administrador para cadastrá-lo.', new.cliente
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists atualizacoes_cliente_cadastrado on public.atualizacoes;
create trigger atualizacoes_cliente_cadastrado
  before insert on public.atualizacoes
  for each row execute function public.atualizacoes_cliente_cadastrado();

notify pgrst, 'reload schema';
