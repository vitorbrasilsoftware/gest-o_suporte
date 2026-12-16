-- Vincula usuários (perfis) aos cadastros de técnico (tecnicos), para que cada
-- um veja os SPEDs, procedimentos e atualizações atribuídos ao seu técnico.
--
-- Como funciona: grava o e-mail de login do usuário em tecnicos.email — o mesmo
-- critério da RLS (tecnico_e_do_usuario). NENHUM registro de SPED, procedimento
-- ou atualização é alterado ou renomeado.
--
-- Rode no SQL Editor do Supabase:
--   1. Rode o PASSO 1 (só leitura) e veja quem está sem vínculo.
--   2. Preencha a lista do PASSO 2 (parte do nome do usuário → nome do técnico)
--      e rode o PASSO 2.
--   3. Rode o PASSO 1 de novo para conferir.

-- ── PASSO 1. Diagnóstico (só leitura) ───────────────────────────────────────
with nomes as (
  select tecnico, 'sped' origem from public.sped_corrections
  union all select tecnico, 'procedimentos' from public.procedimentos
  union all select tecnico, 'atualizacoes' from public.atualizacoes
)
select n.tecnico,
       count(*) filter (where origem = 'sped')          as sped,
       count(*) filter (where origem = 'procedimentos') as procedimentos,
       count(*) filter (where origem = 'atualizacoes')  as atualizacoes,
       t.email as email_no_tecnico,
       coalesce(
         (select p.nome || ' (' || p.email || ')' from public.perfis p
           where p.ativo and (lower(trim(p.nome)) = lower(trim(n.tecnico))
              or (trim(p.email) <> '' and lower(trim(p.email)) = lower(trim(t.email))))
           limit 1),
         '⚠ NENHUM USUÁRIO VÊ') as usuario_vinculado
from nomes n
left join public.tecnicos t on lower(trim(t.nome)) = lower(trim(n.tecnico))
where coalesce(trim(n.tecnico), '') <> ''
group by n.tecnico, t.email
order by usuario_vinculado desc, n.tecnico;

-- Usuários ativos (para conferir nomes e e-mails ao montar a lista do passo 2)
select nome, email, papel, ativo from public.perfis order by nome;


-- ── PASSO 2. Correção ───────────────────────────────────────────────────────
-- Uma linha por vínculo: ('parte do nome OU e-mail do usuário', 'nome exato do técnico').
-- Cada linha precisa achar exatamente 1 usuário e 1 técnico; senão nada é gravado.
do $$
declare
  r          record;
  v_qtd      int;
  v_perfil   public.perfis%rowtype;
  v_tecnico  public.tecnicos%rowtype;
begin
  for r in
    select * from (values
      ('herick brito', 'HERICK MARCIO')
      -- , ('fulano', 'NOME DO TÉCNICO')   -- acrescente outros aqui
    ) as v(usuario, tecnico)
  loop
    -- Usuário
    select count(*) into v_qtd from public.perfis
     where nome ilike '%' || r.usuario || '%' or lower(email) = lower(r.usuario);
    if v_qtd <> 1 then
      raise exception 'Usuário "%": encontrei % perfis (precisa ser 1). Use o e-mail ou um nome mais completo.', r.usuario, v_qtd;
    end if;
    select * into v_perfil from public.perfis
     where nome ilike '%' || r.usuario || '%' or lower(email) = lower(r.usuario);

    if coalesce(trim(v_perfil.email), '') = '' then
      raise exception 'O perfil "%" está sem e-mail.', v_perfil.nome;
    end if;

    -- Técnico (nome exato, sem diferenciar maiúsculas/espaços nas pontas)
    select count(*) into v_qtd from public.tecnicos
     where lower(trim(nome)) = lower(trim(r.tecnico));
    if v_qtd <> 1 then
      raise exception 'Técnico "%": encontrei % cadastros (precisa ser 1).', r.tecnico, v_qtd;
    end if;
    select * into v_tecnico from public.tecnicos
     where lower(trim(nome)) = lower(trim(r.tecnico));

    -- Um usuário = um técnico: tira o e-mail dele de outros técnicos
    update public.tecnicos
       set email = '', updated_at = now()
     where lower(trim(email)) = lower(trim(v_perfil.email))
       and id <> v_tecnico.id;

    -- Vincula
    update public.tecnicos
       set email = v_perfil.email, updated_at = now()
     where id = v_tecnico.id;

    -- Garante acesso: ativo e com papel que enxerga os registros atribuídos
    update public.perfis
       set ativo = true,
           papel = case when papel = 'consulta' then 'tecnico' else papel end
     where id = v_perfil.id;

    raise notice 'Usuário "%" (%) vinculado ao técnico "%".', v_perfil.nome, v_perfil.email, v_tecnico.nome;
  end loop;
end $$;
