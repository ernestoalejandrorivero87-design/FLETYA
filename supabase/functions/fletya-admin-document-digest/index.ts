Deno.serve(async(req)=>{
 const reply=(status:number,body:unknown)=>Response.json(body,{status});
 if(req.method!=="POST")return reply(405,{error:"method"});
 const service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
 const hook=Deno.env.get("DOCUMENT_MAIL_HOOK_SECRET");
 if(!service||!hook||hook.length<48||req.headers.get("x-document-mail-hook")!==hook)return reply(403,{error:"forbidden"});
 const url=Deno.env.get("SUPABASE_URL");
 if(url!=="https://ccdtpwvalqznasstnqxj.supabase.co")return reply(403,{error:"environment"});
 const res=await fetch(url+"/rest/v1/rpc/admin_document_mail_summary_v1",{method:"POST",headers:{apikey:service,Authorization:"Bearer "+service,"Content-Type":"application/json"},body:"{}"});
 if(!res.ok)return reply(502,{error:"summary_failed"});
 const d=await res.json();
 if(![d.expired,d.urgent,d.soon].every(n=>Number.isSafeInteger(n)&&n>=0)||!/^\d{4}-\d{2}-\d{2}$/.test(d.day))return reply(502,{error:"invalid_summary"});
 if(d.expired+d.urgent+d.soon===0)return reply(200,{skipped:"no_alerts"});
 const key=Deno.env.get("RESEND_API_KEY");
 if(!key)return reply(503,{error:"mail_not_configured"});
 const sent=await fetch("https://api.resend.com/emails",{method:"POST",headers:{Authorization:"Bearer "+key,"Content-Type":"application/json","Idempotency-Key":"fletya-document-digest-"+d.day},body:JSON.stringify({from:"FLETYA PRUEBAS <onboarding@resend.dev>",to:["ernestoalejandroriveromoreno@gmail.com"],subject:"FLETYA | Alertas documentales "+d.day,text:"Documentos vencidos: "+d.expired+"\nVencen en 0–7 días: "+d.urgent+"\nVencen en 8–30 días: "+d.soon+"\nConsulta Administración: https://fletya-git-codex-pruebas-consolidacion-fletya.vercel.app/admin"})});
 return sent.ok?reply(200,{accepted:true}):reply(502,{error:"provider_rejected",provider_status:sent.status});
});