begin;
alter table private.driver_push_outbox alter column job_id drop not null;
CREATE OR REPLACE FUNCTION private.queue_driver_push()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if new.type='driver_document_expiry' and new.job_id is null and exists(select 1 from public.profiles p where p.id=new.user_id and p.role='driver') then
 insert into private.driver_push_outbox(notification_id,user_id,job_id) values(new.id,new.user_id,null) on conflict do nothing;
 perform private.wake_driver_push();
 return new;
 end if;
 if new.job_id is not null
 and exists(select 1 from public.profiles p where p.id=new.user_id and p.role='driver')
 and (
   (new.type in ('cash_issue_payment_required','cash_issue_paid','cash_commission_settled','sandbox_refund_adjustment_resolved','sandbox_refund_recovery_confirmed')
     and exists(select 1 from public.jobs j where j.id=new.job_id and j.driver_id=new.user_id))
   or
   (new.type not in ('cash_issue_payment_required','cash_issue_paid','cash_commission_settled','sandbox_refund_adjustment_resolved','sandbox_refund_recovery_confirmed')
     and exists(select 1 from public.jobs j where j.id=new.job_id and j.status='requested' and j.driver_id is null))
 )
 then
  insert into private.driver_push_outbox(notification_id,user_id,job_id) values(new.id,new.user_id,new.job_id) on conflict do nothing;
  perform private.wake_driver_push();
 end if;
 return new;
end $function$
;
CREATE OR REPLACE FUNCTION public.claim_driver_push_batch(p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare output jsonb;
begin
 if not exists(select 1 from private.driver_push_config where enabled
   and secret_hash=encode(sha256(convert_to(coalesce(p_secret,''),'UTF8')),'hex')) then
  raise insufficient_privilege using message='Invalid push authorization';
 end if;
 delete from private.driver_push_outbox where created_at<now()-interval '7 days';
 with candidates as (
  select notification_id from private.driver_push_outbox
  where completed_at is null and attempts<5 and available_at<=now()
   and (locked_until is null or locked_until<now())
  order by available_at,notification_id for update skip locked limit 10
 ), claimed as (
  update private.driver_push_outbox o set attempts=o.attempts+1,locked_until=now()+interval '90 seconds'
  from candidates c where o.notification_id=c.notification_id returning o.*
 )
 select coalesce(jsonb_agg(jsonb_build_object(
  'notification_id',c.notification_id,'user_id',c.user_id,'job_id',c.job_id,'event_type',(select n.type from public.notifications n where n.id=c.notification_id),'attempt',c.attempts,'message',(select n.message from public.notifications n where n.id=c.notification_id and n.type in ('driver_document_expiry','cash_commission_settled','sandbox_refund_adjustment_resolved','sandbox_refund_recovery_confirmed')),
  'devices',coalesce((select jsonb_agg(jsonb_build_object('installation_id',d.installation_id,'token',d.token,'registration_nonce',d.registration_nonce))
   from public.driver_push_devices d join public.profiles p on p.id=d.user_id and p.role='driver'
   where d.user_id=c.user_id and d.enabled
   and private.driver_push_session_active(d.session_id,d.user_id)
   and c.created_at>now()-interval '5 minutes'
   and (
     (c.job_id is null and exists(select 1 from public.notifications n where n.id=c.notification_id and n.user_id=c.user_id and n.job_id is null and n.type='driver_document_expiry'))
     or
     (exists(select 1 from public.notifications n where n.id=c.notification_id and n.type in ('cash_issue_payment_required','cash_issue_paid','cash_commission_settled','sandbox_refund_adjustment_resolved','sandbox_refund_recovery_confirmed'))
       and exists(select 1 from public.jobs j where j.id=c.job_id and j.driver_id=c.user_id))
     or
     (exists(select 1 from public.notifications n where n.id=c.notification_id and n.type not in ('cash_issue_payment_required','cash_issue_paid','cash_commission_settled','sandbox_refund_adjustment_resolved','sandbox_refund_recovery_confirmed'))
       and exists(select 1 from public.jobs j where j.id=c.job_id and j.status='requested' and j.driver_id is null)
       and not exists(select 1 from public.jobs active where active.driver_id=c.user_id and active.status in ('en_route','picked_up')))
   )),'[]'::jsonb)
 )),'[]'::jsonb) into output from claimed c;
 return output;
end $function$
;
commit;