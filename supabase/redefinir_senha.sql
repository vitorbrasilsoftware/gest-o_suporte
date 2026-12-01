-- ════════════════════════════════════════════════════════════════════════════
-- Gestão Suporte — Redefinir senha pelo administrador (sem e-mail)
--
-- Execute este script inteiro no Supabase: Dashboard → SQL Editor → New query.
-- É idempotente: pode ser executado de novo.
--
-- - admin_redefinir_senha(usuario, senha, trocar): só admin. Grava a senha
--   provisória direto em auth.users e marca perfis.trocar_senha.
-- - concluir_troca_senha(): o próprio usuário desmarca perfis.trocar_senha
--   depois de definir a senha definitiva (ele não tem UPDATE em perfis).
-- ════════════════════════════════════════════════════════════════════════════

create extension if not exists pgcrypto with schema extensions;

alter table public.perfis
  add column if not exists trocar_senha boolean not null default false;

create or replace function public.admin_redefinir_senha(p_usuario uuid, p_senha text, p_trocar boolean default true)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if public.papel_atual() is distinct from 'admin' then
    raise exception 'Somente administradores podem redefinir senhas.' using errcode = '42501';
  end if;
  if p_usuario = auth.uid() then
    raise exception 'Para trocar a sua própria senha, use "Alterar senha" no menu.';
  end if;
  if p_senha is null or length(p_senha) < 8 then
    raise exception 'A senha deve ter pelo menos 8 caracteres.';
  end if;

  update auth.users
     set encrypted_password = extensions.crypt(p_senha, extensions.gen_salt('bf')),
         -- o admin está liberando o acesso: não depende de confirmar e-mail
         email_confirmed_at = coalesce(email_confirmed_at, now()),
         updated_at = now()
   where id = p_usuario;
  if not found then
    raise exception 'Usuário não encontrado.';
  end if;

  update public.perfis set trocar_senha = coalesce(p_trocar, true) where id = p_usuario;
end;
$$;

revoke all on function public.admin_redefinir_senha(uuid, text, boolean) from public, anon;
grant execute on function public.admin_redefinir_senha(uuid, text, boolean) to authenticated;

create or replace function public.concluir_troca_senha()
returns void
language sql
security definer
set search_path = public
as $$
  update public.perfis set trocar_senha = false where id = auth.uid();
$$;

revoke all on function public.concluir_troca_senha() from public, anon;
grant execute on function public.concluir_troca_senha() to authenticated;
