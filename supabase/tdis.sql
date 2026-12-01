-- TDIs (rodar uma vez no SQL Editor do Supabase). Idempotente.
--
-- tdis: documento montado pela IA a partir da descrição livre do técnico
--   (tdi.html). Guarda o texto final (titulo + conteudo), a descrição original
--   que o técnico digitou, o cliente e a imagem anexada (data URL JPEG,
--   reduzida no navegador).
-- Visibilidade: o técnico vê só os TDIs que ele criou; o admin e a Qualidade
-- (perfil 'qualidade', somente leitura — ver perfil_qualidade.sql) veem todos.
-- Criar: admin e técnico (sempre em nome de quem está logado). Excluir: só admin.
-- Não há edição depois de salvo.

create table if not exists public.tdis (
  id text primary key,
  cliente text not null,
  titulo text not null default '',
  conteudo text not null default '',
  descricao text not null default '',
  imagem text not null default '',
  criado_por uuid not null default auth.uid() references auth.users (id) on delete cascade,
  criado_por_nome text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists tdis_criado_por_idx on public.tdis (criado_por, created_at desc);

do $$
declare
  p record;
begin
  alter table public.tdis enable row level security;

  for p in select policyname from pg_policies where schemaname = 'public' and tablename = 'tdis' loop
    execute format('drop policy %I on public.tdis', p.policyname);
  end loop;

  revoke all on public.tdis from anon;
  grant select, insert, delete on public.tdis to authenticated;
  revoke update on public.tdis from authenticated;

  create policy "leitura" on public.tdis for select to authenticated
    using (public.papel_atual() in ('admin', 'qualidade')
      or (public.papel_atual() is not null and criado_por = auth.uid()));
  create policy "criacao" on public.tdis for insert to authenticated
    with check (public.papel_atual() in ('admin', 'tecnico') and criado_por = auth.uid());
  create policy "exclusao" on public.tdis for delete to authenticated
    using (public.papel_atual() = 'admin');
end $$;

notify pgrst, 'reload schema';
