-- Atualizações do sistema (rodar uma vez no SQL Editor do Supabase). Idempotente.
--
-- atualizacoes: cada linha é uma atualização feita (ou a fazer) em um cliente.
--   tipo 'banco'   — atualização do banco de dados (versao = versão aplicada);
--   tipo 'estacao' — atualização das estações (estacoes = quais/quantas).
--   realizada + realizada_em + confirmado_por registram a confirmação de que a
--   atualização foi feita.
-- Visibilidade: o admin vê todas; o técnico as atribuídas a ele + as realizadas
-- por outros técnicos. O técnico cadastra atualizações dele (só para cliente
-- cadastrado) e confirma; editar e excluir é só do admin.

create table if not exists public.atualizacoes (
  id text primary key,
  tipo text not null,
  cliente text not null,
  tecnico text not null default '',
  data_prevista text not null default '',     -- DD/MM/YYYY
  versao text not null default '',
  estacoes text not null default '',          -- só tipo 'estacao'
  observacao text not null default '',
  realizada boolean not null default false,
  realizada_em text not null default '',      -- DD/MM/YYYY
  confirmado_por text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.atualizacoes drop constraint if exists atualizacoes_tipo_check;
alter table public.atualizacoes add constraint atualizacoes_tipo_check
  check (tipo in ('banco', 'estacao'));

-- ── A atualização é do usuário logado? ──────────────────────────────────────
-- Mesmo vínculo usuário ↔ técnico de SPED e procedimentos. A função
-- tecnico_e_do_usuario() também é criada em auth.sql; ela é repetida aqui (com
-- o mesmo corpo) para este arquivo funcionar sozinho, em qualquer ordem.
-- Ao alterar uma, altere a outra.
create or replace function public.tecnico_e_do_usuario(tecnico_registro text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.perfis p
    where p.id = auth.uid() and p.ativo
      and (
        lower(trim(p.nome)) = lower(trim(coalesce(tecnico_registro, '')))
        or exists (
          select 1 from public.tecnicos t
          where lower(trim(t.email)) = lower(trim(p.email)) and trim(p.email) <> ''
            and lower(trim(t.nome)) = lower(trim(coalesce(tecnico_registro, '')))
        )
      )
  )
$$;

revoke all on function public.tecnico_e_do_usuario(text) from public, anon;
grant execute on function public.tecnico_e_do_usuario(text) to authenticated;

create or replace function public.atualizacao_do_usuario(tecnico_atualizacao text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.tecnico_e_do_usuario(tecnico_atualizacao)
$$;

revoke all on function public.atualizacao_do_usuario(text) from public, anon;
grant execute on function public.atualizacao_do_usuario(text) to authenticated;

-- ── Um cliente, um técnico (enquanto houver atualização pendente) ─────────────
-- Se o cliente já tem atualização pendente com um técnico, não pode receber
-- atualização pendente de outro técnico. Depois que todas as dele forem
-- realizadas, o cliente fica livre para outro técnico.
create or replace function public.atualizacoes_cliente_um_tecnico()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  outro text;
begin
  if new.realizada then
    return new;
  end if;
  select a.tecnico into outro
  from public.atualizacoes a
  where a.id <> new.id
    and not a.realizada
    and lower(trim(a.cliente)) = lower(trim(new.cliente))
    and lower(trim(a.tecnico)) <> lower(trim(new.tecnico))
  limit 1;
  if outro is not null then
    raise exception 'O cliente "%" já tem atualização pendente com o técnico %.', new.cliente, outro
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists atualizacoes_cliente_um_tecnico on public.atualizacoes;
create trigger atualizacoes_cliente_um_tecnico
  before insert or update on public.atualizacoes
  for each row execute function public.atualizacoes_cliente_um_tecnico();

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

-- ── Técnico só confirma ─────────────────────────────────────────────────────
-- A policy de UPDATE deixa o técnico alterar a linha dele; este trigger
-- garante que a única alteração possível seja marcar como realizada (não muda
-- outros campos nem desfaz a confirmação). Admin altera tudo.
create or replace function public.atualizacoes_tecnico_so_confirma()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if public.papel_atual() = 'admin' then
    return new;
  end if;
  if old.realizada
     or not new.realizada
     or new.tipo is distinct from old.tipo
     or new.cliente is distinct from old.cliente
     or new.tecnico is distinct from old.tecnico
     or new.data_prevista is distinct from old.data_prevista
     or new.versao is distinct from old.versao
     or new.estacoes is distinct from old.estacoes
     or new.observacao is distinct from old.observacao then
    raise exception 'O técnico só pode marcar a atualização como realizada.'
      using errcode = '42501';
  end if;
  new.id := old.id;
  new.created_at := old.created_at;
  return new;
end;
$$;

drop trigger if exists atualizacoes_tecnico_so_confirma on public.atualizacoes;
create trigger atualizacoes_tecnico_so_confirma
  before update on public.atualizacoes
  for each row execute function public.atualizacoes_tecnico_so_confirma();

do $$
declare
  p record;
begin
  alter table public.atualizacoes enable row level security;

  for p in select policyname from pg_policies where schemaname = 'public' and tablename = 'atualizacoes' loop
    execute format('drop policy %I on public.atualizacoes', p.policyname);
  end loop;

  revoke all on public.atualizacoes from anon;
  grant select, insert, update, delete on public.atualizacoes to authenticated;

  -- Admin: tudo. Técnico: vê as atribuídas a ele + as já realizadas por outros
  -- técnicos (consulta da equipe); cadastra atualizações atribuídas a ele
  -- (cliente cadastrado — validado na tela) e só pode marcar as dele como
  -- realizadas (trigger acima); não edita, não exclui. Consulta: nada.
  create policy "leitura" on public.atualizacoes for select to authenticated
    using (public.papel_atual() = 'admin'
      or (public.papel_atual() = 'tecnico' and (public.atualizacao_do_usuario(tecnico) or realizada)));
  create policy "escrita_insert" on public.atualizacoes for insert to authenticated
    with check (public.papel_atual() = 'admin'
      or (public.papel_atual() = 'tecnico' and public.atualizacao_do_usuario(tecnico)));
  create policy "escrita_update" on public.atualizacoes for update to authenticated
    using (public.papel_atual() = 'admin'
      or (public.papel_atual() = 'tecnico' and public.atualizacao_do_usuario(tecnico)))
    with check (public.papel_atual() = 'admin'
      or (public.papel_atual() = 'tecnico' and public.atualizacao_do_usuario(tecnico)));
  create policy "escrita_delete" on public.atualizacoes for delete to authenticated
    using (public.papel_atual() = 'admin');
end $$;

notify pgrst, 'reload schema';
