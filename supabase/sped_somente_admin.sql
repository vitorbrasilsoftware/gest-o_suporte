-- ════════════════════════════════════════════════════════════════════════════
-- Gestão Suporte — SPED: técnico só cria; editar e excluir é só do admin
-- Vale para os lançamentos (sped_corrections) e os clientes do SPED
-- (sped_clients). Consulta e qualidade já não alteram nada.
--
-- Execute no Supabase: Dashboard → SQL Editor → New query.
-- Idempotente. O auth.sql já cria as policies desta forma; este script serve
-- para aplicar a mudança sem rodar o auth.sql inteiro.
-- ════════════════════════════════════════════════════════════════════════════

-- Lançamentos do SPED
drop policy if exists "escrita_update" on public.sped_corrections;
drop policy if exists "escrita_delete" on public.sped_corrections;

create policy "escrita_update" on public.sped_corrections
  for update to authenticated
  using (public.papel_atual() = 'admin')
  with check (public.papel_atual() = 'admin');

create policy "escrita_delete" on public.sped_corrections
  for delete to authenticated
  using (public.papel_atual() = 'admin');

-- Clientes do SPED
drop policy if exists "escrita_update" on public.sped_clients;
drop policy if exists "escrita_delete" on public.sped_clients;

create policy "escrita_update" on public.sped_clients
  for update to authenticated
  using (public.papel_atual() = 'admin')
  with check (public.papel_atual() = 'admin');

create policy "escrita_delete" on public.sped_clients
  for delete to authenticated
  using (public.papel_atual() = 'admin');
