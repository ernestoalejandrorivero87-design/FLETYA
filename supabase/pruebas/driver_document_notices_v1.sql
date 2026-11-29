begin;
create table private.driver_document_notice_log_v1 (
 document_id uuid not null references private.driver_document_reviews_v1(id),
 milestone integer not null check(milestone in (30,15,7,1,-1)),
 notification_id uuid not null unique references public.notifications(id),
 created_at timestamptz not null default now(),
 primary key(document_id,milestone)
);
alter table private.driver_document_notice_log_v1 enable row level security;
revoke all on private.driver_document_notice_log_v1 from public,anon,authenticated;
create function private.generate_driver_document_notices_v1() returns integer language plpgsql security definer set search_path='' as $$
declare d record; n uuid; m integer; count_sent integer:=0; label text;
begin
perform pg_catalog.pg_advisory_xact_lock(73129061);
for d in select x.*, x.expires_on-(now() at time zone 'America/Cancun')::date as days_left from
(select distinct on (r.driver_id,r.document_type) r.* from private.driver_document_reviews_v1 r join public.profiles p on p.id=r.driver_id where r.review_state='approved' and p.role='driver' and p.driver_status='approved' order by r.driver_id,r.document_type,r.created_at desc,r.id desc) x where x.expires_on is not null and x.expires_on <= (now() at time zone 'America/Cancun')::date+30
loop
m:=case when d.days_left<0 then -1 when d.days_left<=1 then 1 when d.days_left<=7 then 7 when d.days_left<=15 then 15 else 30 end;
if exists(select 1 from private.driver_document_notice_log_v1 l where l.document_id=d.id and l.milestone=m) then continue; end if;
label:=case d.document_type when 'license' then 'Licencia de conducir' when 'registration' then 'Tarjeta de circulación' when 'mobility_permit' then 'Permiso de movilidad' when 'portrait' then 'Fotografía personal' else 'Fotografía del vehículo' end;
insert into public.notifications(user_id,title,message,type) values(d.driver_id,case when m=-1 then 'Documento vencido' else 'Renueva tu documentación' end,label||': '||case when d.days_left<0 then 'venció el '||d.expires_on::text||'. Renueva el documento para aceptar nuevos servicios.' when d.days_left=0 then 'vence hoy. Presenta tu renovación.' else 'vence en '||d.days_left::text||' día(s). Presenta tu renovación.' end,'driver_document_expiry') returning id into n;
insert into private.driver_document_notice_log_v1(document_id,milestone,notification_id) values(d.id,m,n);
count_sent:=count_sent+1;
end loop;
return count_sent;
end $$;
revoke all on function private.generate_driver_document_notices_v1() from public,anon,authenticated;
commit;