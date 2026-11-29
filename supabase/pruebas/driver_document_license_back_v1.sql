-- PRUEBAS only: independent reverse side of driving license.
begin;
alter table private.driver_document_reviews_v1 drop constraint driver_document_reviews_v1_document_type_check;
alter table private.driver_document_reviews_v1 add constraint driver_document_reviews_v1_document_type_check check(document_type in ('portrait','license','license_back','vehicle','registration','mobility_permit'));
alter policy driver_documents_upload on storage.objects with check (bucket_id='driver-documents' and private.owns_driver_document_path(name) and name ~ '^[0-9a-f-]{36}/(portrait|license|license_back|vehicle|registration|mobility_permit)/[0-9a-f-]{36}\.(jpg|png|pdf)$');
do $migration$
declare s text;
begin
s:=pg_get_functiondef('private.register_driver_document_v1(text,text,date)'::regprocedure);
s:=replace(s,'''portrait'',''license'',''vehicle''','''portrait'',''license'',''license_back'',''vehicle''');
if position('license_back' in s)=0 then raise exception 'Unexpected registration function'; end if;
execute s;
s:=pg_get_functiondef('private.driver_documents_ready_v1(uuid)'::regprocedure);
s:=replace(s,'''portrait'',''license'',''vehicle'',''registration''','''portrait'',''license'',''license_back'',''vehicle'',''registration''');
if position('license_back' in s)=0 then raise exception 'Unexpected approval function'; end if;
execute s;
end $migration$;
commit;
