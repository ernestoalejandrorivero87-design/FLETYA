begin;
create or replace function private.driver_documents_ready_v1(p_driver uuid) returns boolean language sql stable security definer set search_path='' as $$
select exists(select 1 from public.profiles where id=p_driver and role='driver')
and not exists(select 1 from unnest(array['portrait','license','vehicle','registration']) required(kind)
where not exists(select 1 from (select d.* from private.driver_document_reviews_v1 d where d.driver_id=p_driver and d.document_type=required.kind and d.review_state='approved' order by d.created_at desc,d.id desc limit 1) latest
where (latest.expires_on is null or latest.expires_on >= (now() at time zone 'America/Cancun')::date)
and exists(select 1 from storage.objects o where o.bucket_id='driver-documents' and o.name=latest.object_path)));
$$;
create or replace function private.my_driver_documents_v1() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and role='driver') then raise insufficient_privilege; end if;
return coalesce((select jsonb_agg(to_jsonb(d)||jsonb_build_object('effective_approved',coalesce(a.valid,false),'effective_expires_on',a.expires_on) order by d.document_type)
from (select distinct on(document_type) id,document_type,object_path,review_state,expires_on,review_note,created_at from private.driver_document_reviews_v1 where driver_id=auth.uid() order by document_type,created_at desc,id desc) d
left join lateral (select r.expires_on,(r.expires_on is null or r.expires_on >= (now() at time zone 'America/Cancun')::date) and exists(select 1 from storage.objects o where o.bucket_id='driver-documents' and o.name=r.object_path) as valid from private.driver_document_reviews_v1 r where r.driver_id=auth.uid() and r.document_type=d.document_type and r.review_state='approved' order by r.created_at desc,r.id desc limit 1) a on true),'[]'::jsonb);
end $$;
commit;