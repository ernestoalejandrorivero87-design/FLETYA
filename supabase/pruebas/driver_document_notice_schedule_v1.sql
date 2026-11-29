-- PRUEBAS only. cron.timezone verified GMT; 13:00 UTC = 08:00 Cancun.
select cron.schedule('fletya-driver-document-notices-v1','0 13 * * *','select private.generate_driver_document_notices_v1();');