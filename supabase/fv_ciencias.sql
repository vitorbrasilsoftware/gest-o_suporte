-- Ciência do Financeiro sobre a Força de Vendas (rodar uma vez no SQL Editor do Supabase).
--
-- Em forca-vendas.html o técnico/admin gera um link com um retrato (snapshot) da
-- lista de clientes e licenças VEM/ATS naquele momento. O Financeiro abre
-- ciencia-fv.html?token=... sem login, confere a lista e registra a ciência
-- de cada cliente individualmente.
--
-- Pode ser rodado de novo (é idempotente) — inclusive sobre a versão anterior,
-- em que a ciência valia para a lista inteira.
--
-- A tabela continua fechada para a anon key: quem não está logado só alcança
-- as duas funções abaixo, e só com o token (aleatório, 64 caracteres hex).

create table if not exists public.fv_ciencias (
  id uuid primary key,
  token text not null unique,
  conteudo text not null default 'ambos' check (conteudo in ('ambos', 'vem', 'automacao')),
  -- [{ nome, cpfCnpj, vem: int|null, automacao: int|null, confirmadoEm?, confirmadoPor?, observacao? }]
  -- vem/automacao null = cliente não tem o produto; confirmado* = ciência daquele cliente
  clientes jsonb not null default '[]'::jsonb,
  criado_em timestamptz not null default now(),
  criado_por text not null default '',
  confirmado_em timestamptz,
  confirmado_por text,
  confirmacao_observacao text
);

alter table public.fv_ciencias enable row level security;

drop policy if exists "leitura" on public.fv_ciencias;
drop policy if exists "escrita_insert" on public.fv_ciencias;
drop policy if exists "escrita_delete" on public.fv_ciencias;

revoke all on public.fv_ciencias from anon;
grant select, insert, delete on public.fv_ciencias to authenticated;

create policy "leitura" on public.fv_ciencias
  for select to authenticated using (public.papel_atual() is not null);
create policy "escrita_insert" on public.fv_ciencias
  for insert to authenticated with check (public.papel_atual() in ('admin', 'tecnico'));
create policy "escrita_delete" on public.fv_ciencias
  for delete to authenticated using (public.papel_atual() in ('admin', 'tecnico'));
-- Sem policy de UPDATE: a confirmação só acontece por fv_ciencia_confirmar.

create or replace function public.fv_ciencia_json(c public.fv_ciencias)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'conteudo', c.conteudo,
    'clientes', c.clientes,
    'criadoEm', c.criado_em,
    'criadoPor', c.criado_por,
    'confirmadoEm', c.confirmado_em,
    'confirmadoPor', c.confirmado_por,
    'confirmacaoObservacao', c.confirmacao_observacao
  );
$$;

revoke all on function public.fv_ciencia_json(public.fv_ciencias) from public, anon, authenticated;

-- Devolve o retrato do link (ou null se o token não existir / foi excluído).
create or replace function public.fv_ciencia_obter(p_token text)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select public.fv_ciencia_json(c) from public.fv_ciencias c where c.token = p_token;
$$;

-- Ciência individual: confirma um cliente da lista (posição p_indice, a partir de 0).
-- Grava confirmadoEm/confirmadoPor/observacao dentro do item de `clientes`; um
-- cliente já confirmado não é sobrescrito. Quando o último cliente é confirmado,
-- confirmado_em/confirmado_por do link registram a conclusão.
drop function if exists public.fv_ciencia_confirmar(text, text, text);

create or replace function public.fv_ciencia_confirmar(p_token text, p_indice integer, p_nome text, p_observacao text default '')
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_nome text := left(btrim(coalesce(p_nome, '')), 120);
  v_obs text := left(btrim(coalesce(p_observacao, '')), 2000);
  v_row public.fv_ciencias;
begin
  if v_nome = '' then
    raise exception 'Informe seu nome para registrar a ciência.';
  end if;

  update public.fv_ciencias
     set clientes = jsonb_set(
           clientes,
           array[p_indice::text],
           (clientes -> p_indice) || jsonb_build_object('confirmadoEm', now(), 'confirmadoPor', v_nome, 'observacao', v_obs))
   where token = p_token
     and p_indice >= 0
     and p_indice < jsonb_array_length(clientes)
     and (clientes -> p_indice ->> 'confirmadoEm') is null
  returning * into v_row;

  if found then
    if not exists (select 1 from jsonb_array_elements(v_row.clientes) e where e ->> 'confirmadoEm' is null) then
      update public.fv_ciencias
         set confirmado_em = now(), confirmado_por = v_nome
       where id = v_row.id
      returning * into v_row;
    end if;
  else
    select * into v_row from public.fv_ciencias where token = p_token;
    if not found then return null; end if;
  end if;

  return public.fv_ciencia_json(v_row);
end;
$$;

revoke all on function public.fv_ciencia_obter(text) from public;
revoke all on function public.fv_ciencia_confirmar(text, integer, text, text) from public;
grant execute on function public.fv_ciencia_obter(text) to anon, authenticated;
grant execute on function public.fv_ciencia_confirmar(text, integer, text, text) to anon, authenticated;

-- Faz a API (PostgREST) enxergar as funções novas/alteradas na hora.
notify pgrst, 'reload schema';
