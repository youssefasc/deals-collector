-- كل متجر يتحدث كل ١٠-١٥ دقيقة: متاجر "مخصوصة" ليها جدولة لوحدها كل دقيقة، والباقي بيتقسم على الجامعين العامين.
alter table public.collect_jobs add column if not exists dedicated boolean not null default false;

create or replace function public.claim_collect_job(p_store text default null)
 returns setof collect_jobs language plpgsql security definer set search_path to 'public' as $function$
declare cfg jsonb;
begin
  select value into cfg from collector_state where key = 'config';
  return query
  update collect_jobs j set locked_until = now() + interval '170 seconds', updated_at = now()
  where j.store = (
    select c.store from collect_jobs c
    where c.enabled
      and (case when p_store is not null then c.store = p_store else not c.dedicated end)
      and c.next_run <= now()
      and (c.locked_until is null or c.locked_until < now())
      and coalesce(cfg->>('off_store_' || c.store), 'false') <> 'true'
    order by c.next_run limit 1 for update skip locked)
  returning j.*;
end $function$;

update public.collect_jobs set dedicated = true where store in ('amazon', 'amazon_hot');

-- متاجر جديدة على السحابة (بتتجرب الأول بنداء مباشر قبل ما تاخد جدولة)
insert into public.collect_jobs(store, enabled, interval_min, next_run, dedicated) values
  ('noon_minutes', true, 5, now(), true),
  ('orange', true, 10, now(), true),
  ('carrefour', true, 0, now(), true),
  ('amazon_now_hot', true, 10, now(), true)
on conflict (store) do nothing;
