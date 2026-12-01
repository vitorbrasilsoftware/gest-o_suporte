-- Perfil "Qualidade" (rodar uma vez no SQL Editor do Supabase). Idempotente.
--
-- Libera o papel 'qualidade' na tabela perfis. O usuário Qualidade é somente
-- leitura: vê os TDIs de todos os técnicos (policy em tdis.sql) e, por padrão,
-- só a rotina TDI no menu (o admin pode liberar outras em usuarios.html).
-- Em SPED, procedimentos e atualizações ele não vê nada (são só do técnico
-- responsável e do admin).
--
-- Depois deste arquivo, rode também supabase/tdis.sql.

alter table public.perfis drop constraint if exists perfis_papel_check;
alter table public.perfis add constraint perfis_papel_check
  check (papel in ('admin', 'tecnico', 'consulta', 'qualidade'));

notify pgrst, 'reload schema';
