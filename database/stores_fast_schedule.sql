-- Applied as migration "stores_fast_schedule" (Dec 11): fast stores get their own every-minute caller,
-- light ones share the two general callers (cloud_collect_a / cloud_collect_b).
update public.collect_jobs set dedicated=true,  interval_min=0  where store in ('btech','amazon_now');
update public.collect_jobs set dedicated=false where store in ('amazon_hot','amazon_now_hot','orange');
update public.collect_jobs set interval_min=10 where store in ('we','dream2000','orange');
update public.collect_jobs set interval_min=5  where store='etisalat';
select cron.unschedule('amazon_hot');
select cron.schedule('noon_minutes_run', '* * * * *', $$select public.trigger_collect('noon_minutes')$$);
select cron.schedule('btech_run',        '* * * * *', $$select public.trigger_collect('btech')$$);
select cron.schedule('amazon_now_run',   '* * * * *', $$select public.trigger_collect('amazon_now')$$);
-- Tested from the cloud and switched off again (they stay on the GitHub browser collector):
--   orange    → the store closes the connection from cloud servers
--   carrefour → plain pages carry no products without a real browser
update public.collect_jobs set enabled=false where store in ('orange','carrefour');
-- Orange on the GitHub collector: catalog feed every 10 minutes (was 120)
update public.collector_state set value = jsonb_set(value::jsonb, '{feeds,0,every_min}', '10'::jsonb)
 where key='config' and value::jsonb #>> '{feeds,0,store}' = 'orange';
