-- Escala dos técnicos (rodar uma vez no SQL Editor do Supabase). Idempotente.
--
-- escala_config: uma linha só (id = 'principal') com os horários, as equipes e
--   a semana de referência do revezamento. A cada semana as equipes avançam
--   para o próximo horário (equipes com "fixo": true no JSONB não revezam; as outras giram entre os horários restantes).
-- escala_excecoes: mudanças sem reescrever o histórico:
--   'inverter'       — inverte as equipes só numa semana;
--   'inverter_daqui' — inverte as equipes dessa semana em diante (as semanas
--                      anteriores continuam como estavam);
--   'tecnico'        — muda o horário de um técnico (ou marca folga/ausência)
--                      num período.

create table if not exists public.escala_config (
  id text primary key default 'principal',
  -- [{ id, nome, periodos: [{ inicio: "08:00", fim: "11:00" }, ...] }]
  turnos jsonb not null default '[]'::jsonb,
  -- [{ id, nome, turnoReferenciaId, tecnicos: ["Nome do técnico", ...] }]
  equipes jsonb not null default '[]'::jsonb,
  -- Segunda-feira da semana de referência, DD/MM/YYYY
  semana_referencia text not null default '',
  updated_at timestamptz not null default now()
);

create table if not exists public.escala_excecoes (
  id text primary key,
  tipo text not null,
  data_inicio text not null,          -- DD/MM/YYYY (inversões: segunda da semana)
  data_fim text not null,             -- DD/MM/YYYY (inversões: igual a data_inicio)
  tecnico text not null default '',   -- só tipo 'tecnico'
  turno_id text not null default '',  -- só tipo 'tecnico'; vazio = folga/ausente
  motivo text not null default '',
  created_at timestamptz not null default now()
);

alter table public.escala_excecoes drop constraint if exists escala_excecoes_tipo_check;
alter table public.escala_excecoes add constraint escala_excecoes_tipo_check
  check (tipo in ('inverter', 'inverter_daqui', 'tecnico'));

do $$
declare
  t text;
  p record;
begin
  foreach t in array array['escala_config', 'escala_excecoes'] loop
    execute format('alter table public.%I enable row level security', t);

    for p in select policyname from pg_policies where schemaname = 'public' and tablename = t loop
      execute format('drop policy %I on public.%I', p.policyname, t);
    end loop;

    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);

    execute format(
      'create policy "leitura" on public.%I for select to authenticated using (public.papel_atual() is not null)', t);
    execute format(
      'create policy "escrita_insert" on public.%I for insert to authenticated with check (public.papel_atual() in (''admin'', ''tecnico''))', t);
    execute format(
      'create policy "escrita_update" on public.%I for update to authenticated using (public.papel_atual() in (''admin'', ''tecnico'')) with check (public.papel_atual() in (''admin'', ''tecnico''))', t);
    execute format(
      'create policy "escrita_delete" on public.%I for delete to authenticated using (public.papel_atual() in (''admin'', ''tecnico''))', t);
  end loop;
end $$;

notify pgrst, 'reload schema';
