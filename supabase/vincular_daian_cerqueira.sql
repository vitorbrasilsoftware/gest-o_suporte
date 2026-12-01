-- Vincula o usuário "Daian Cerqueira" ao cadastro de técnico dele, para que
-- ele veja os SPEDs, procedimentos e atualizações atribuídos a ele.
--
-- Por que não aparecia: a RLS (tecnico_e_do_usuario) só libera a linha se
--   (a) o nome do perfil for igual ao campo "tecnico" do registro, OU
--   (b) existir em "tecnicos" um cadastro com o MESMO e-mail do perfil e com
--       o nome igual ao campo "tecnico" do registro.
-- Se o técnico está cadastrado como "Daian" (ou sem e-mail / com outro e-mail),
-- nenhuma das duas bate. Além disso o perfil precisa estar ativo e com papel
-- "tecnico" (o papel "consulta" não vê SPED, procedimentos nem atualizações).
--
-- Rode no SQL Editor do Supabase. Passo 1 é só leitura; passo 2 corrige.

-- ── 1. Diagnóstico (só leitura) ─────────────────────────────────────────────
select 'perfil' as origem, nome, email, papel, ativo::text as extra
  from public.perfis where nome ilike '%daian%' or email ilike '%daian%'
union all
select 'tecnicos', nome, email, null, null
  from public.tecnicos where nome ilike '%daian%'
union all
select 'procedimentos', tecnico, null, null, count(*)::text
  from public.procedimentos where tecnico ilike '%daian%' group by tecnico
union all
select 'sped_corrections', tecnico, null, null, count(*)::text
  from public.sped_corrections where tecnico ilike '%daian%' group by tecnico
union all
select 'atualizacoes', tecnico, null, null, count(*)::text
  from public.atualizacoes where tecnico ilike '%daian%' group by tecnico;

-- ── 2. Correção ─────────────────────────────────────────────────────────────
do $$
declare
  v_perfil   public.perfis%rowtype;
  v_qtd      int;
  v_tecnico  text;
begin
  -- Perfil do usuário (precisa ser exatamente um)
  select count(*) into v_qtd from public.perfis where nome ilike '%daian%';
  if v_qtd <> 1 then
    raise exception 'Esperava 1 perfil com "daian" no nome, encontrei %. Ajuste o filtro.', v_qtd;
  end if;
  select * into v_perfil from public.perfis where nome ilike '%daian%';

  if coalesce(trim(v_perfil.email), '') = '' then
    raise exception 'O perfil % está sem e-mail.', v_perfil.nome;
  end if;

  -- Cadastro de técnico (precisa ser exatamente um)
  select count(*) into v_qtd from public.tecnicos where nome ilike '%daian%';
  if v_qtd <> 1 then
    raise exception 'Esperava 1 técnico com "daian" no nome, encontrei %. Ajuste o filtro.', v_qtd;
  end if;
  select nome into v_tecnico from public.tecnicos where nome ilike '%daian%';

  -- Vincula pelo e-mail: técnico com o mesmo e-mail do perfil
  update public.tecnicos
     set email = v_perfil.email
   where nome ilike '%daian%';

  -- Garante perfil ativo e com papel que enxerga os registros atribuídos
  update public.perfis
     set ativo = true,
         papel = case when papel = 'consulta' then 'tecnico' else papel end
   where id = v_perfil.id;

  -- Padroniza o nome nos registros que usam outra grafia (ex.: "daian " com
  -- espaço/maiúscula diferente) para o nome exato do cadastro de técnico
  update public.procedimentos    set tecnico = v_tecnico
   where tecnico ilike '%daian%' and tecnico <> v_tecnico;
  update public.sped_corrections set tecnico = v_tecnico
   where tecnico ilike '%daian%' and tecnico <> v_tecnico;
  -- No SQL Editor não há usuário logado, e o trigger que impede o técnico de
  -- editar atualizações recusaria esta troca de nome; desliga só durante ela.
  alter table public.atualizacoes disable trigger atualizacoes_tecnico_so_confirma;
  update public.atualizacoes     set tecnico = v_tecnico
   where tecnico ilike '%daian%' and tecnico <> v_tecnico;
  alter table public.atualizacoes enable trigger atualizacoes_tecnico_so_confirma;

  raise notice 'Perfil "%" (%) vinculado ao técnico "%".', v_perfil.nome, v_perfil.email, v_tecnico;
end $$;
