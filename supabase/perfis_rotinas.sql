-- Rotinas liberadas por usuário (rodar uma vez no SQL Editor do Supabase). Idempotente.
--
-- perfis.rotinas: lista das páginas que o usuário pode usar, ex.:
--   ["agenda.html", "procedimentos.html", "atualizacoes.html"]
--   null = todas as rotinas liberadas (padrão; é como os usuários já existentes ficam).
-- Editado pelo administrador em usuarios.html. Só o admin altera perfis (policy
-- "perfis_update_admin" de auth.sql), então o usuário não consegue se liberar.
-- Administrador sempre acessa tudo, independentemente desta coluna.

alter table public.perfis add column if not exists rotinas jsonb;

alter table public.perfis drop constraint if exists perfis_rotinas_array_check;
alter table public.perfis add constraint perfis_rotinas_array_check
  check (rotinas is null or jsonb_typeof(rotinas) = 'array');

notify pgrst, 'reload schema';
