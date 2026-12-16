-- ════════════════════════════════════════════════════════════════════════════
-- Gestão Suporte — Consulta da equipe
-- O técnico passa a VER também o que outros técnicos já fizeram, para pesquisar
-- nas telas de SPED, Procedimentos e Atualizações:
--   • procedimentos com status "Concluído";
--   • sped_corrections com status "Corrigido";
--   • atualizacoes com realizada = true.
-- O que está pendente continua visível só para o técnico responsável (e o
-- admin). A escrita NÃO muda: o técnico só altera o que é dele (e o SPED segue
-- editável/excluível só pelo admin). Consulta e qualidade continuam sem ver.
--
-- Execute no Supabase: Dashboard → SQL Editor → New query.
-- Idempotente. auth.sql e atualizacoes.sql já criam as policies desta forma;
-- este script serve para aplicar a mudança sem rodá-los inteiros.
-- ════════════════════════════════════════════════════════════════════════════

drop policy if exists "leitura" on public.procedimentos;
create policy "leitura" on public.procedimentos
  for select to authenticated
  using (public.papel_atual() = 'admin'
    or (public.papel_atual() = 'tecnico'
      and (public.tecnico_e_do_usuario(tecnico) or lower(status) in ('concluído', 'concluido'))));

drop policy if exists "leitura" on public.sped_corrections;
create policy "leitura" on public.sped_corrections
  for select to authenticated
  using (public.papel_atual() = 'admin'
    or (public.papel_atual() = 'tecnico'
      and (public.tecnico_e_do_usuario(tecnico) or lower(status) = 'corrigido')));

drop policy if exists "leitura" on public.atualizacoes;
create policy "leitura" on public.atualizacoes
  for select to authenticated
  using (public.papel_atual() = 'admin'
    or (public.papel_atual() = 'tecnico'
      and (public.atualizacao_do_usuario(tecnico) or realizada)));
