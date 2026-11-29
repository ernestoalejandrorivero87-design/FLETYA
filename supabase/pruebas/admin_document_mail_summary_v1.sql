create or replace function public.admin_document_mail_summary_v1() returns jsonb language sql stable security definer set search_path='' as $$
select jsonb_build_object('day',(now() at time zone 'America/Cancun')::date,'expired',count(*) filter(where (d->>'days_remaining')::int<0),'urgent',count(*) filter(where (d->>'days_remaining')::int between 0 and 7),'soon',count(*) filter(where (d->>'days_remaining')::int between 8 and 30)) from (select distinct driver_id from private.driver_document_reviews_v1) r cross join lateral jsonb_array_elements(private.driver_document_expiry_status_v1(r.driver_id)) d
$$;
revoke all on function public.admin_document_mail_summary_v1() from public,anon,authenticated;
grant execute on function public.admin_document_mail_summary_v1() to service_role;