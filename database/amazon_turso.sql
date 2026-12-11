-- أمازون الأساسي: بيتجمع هنا (دالة collect) وبيتخزن في Turso (الموقع على Vercel بيسحبه كل دقيقة).
-- الصندوق ده صغير ومؤقت: كل صف بيتمسح أول ما يتنقل لـ Turso، واللي يقعد أكتر من ٦ ساعات بيتمسح لوحده.
create table if not exists public.amazon_inbox (
  id bigserial primary key,
  items jsonb not null,
  created_at timestamptz not null default now(),
  taken_at timestamptz
);
alter table public.amazon_inbox enable row level security;

create or replace function public.amazon_inbox_take(p_max int default 20)
returns table(id bigint, items jsonb) language sql security definer set search_path = public as $$
  update amazon_inbox a set taken_at = now()
  where a.id in (select b.id from amazon_inbox b
                 where b.taken_at is null or b.taken_at < now() - interval '3 minutes'
                 order by b.id limit least(greatest(p_max, 1), 40) for update skip locked)
  returning a.id, a.items;
$$;

create or replace function public.amazon_inbox_done(p_ids bigint[])
returns int language sql security definer set search_path = public as $$
  with d as (delete from amazon_inbox where id = any(p_ids) and taken_at is not null returning 1)
  select count(*)::int from d;
$$;

create or replace function public.amazon_inbox_stats()
returns jsonb language sql security definer set search_path = public as $$
  select jsonb_build_object('rows', count(*), 'oldest', min(created_at)) from amazon_inbox;
$$;

revoke all on function public.amazon_inbox_take(int), public.amazon_inbox_done(bigint[]), public.amazon_inbox_stats() from public;
grant execute on function public.amazon_inbox_take(int), public.amazon_inbox_done(bigint[]), public.amazon_inbox_stats() to anon, authenticated;

-- الطابور العام (كل دقيقة) ميلمسش أمازون الأساسي؛ ليه نداءات خاصة بيه.
-- amazon_hot بيلتزم بميعاده (كل ١٠ دقايق) حتى لو اتنادى بالاسم.
create or replace function public.claim_collect_job(p_store text default null::text)
returns setof collect_jobs language plpgsql security definer set search_path to 'public' as $function$
declare cfg jsonb;
begin
  select value into cfg from collector_state where key = 'config';
  return query
  update collect_jobs j set locked_until = now() + interval '170 seconds', updated_at = now()
  where j.store = (
    select c.store from collect_jobs c
    where c.enabled and (p_store is not null and c.store = p_store
                         or p_store is null and c.next_run <= now() and c.store not in ('amazon', 'amazon_hot'))
      and (c.store <> 'amazon_hot' or c.next_run <= now() or c.cursor is not null)
      and (c.locked_until is null or c.locked_until < now())
      and coalesce(cfg->>('off_store_' || c.store), 'false') <> 'true'
    order by c.next_run limit 1 for update skip locked)
  returning j.*;
end $function$;

insert into public.collect_jobs(store, enabled, interval_min, next_run)
values ('amazon_hot', false, 10, now()), ('amazon', false, 0, now())
on conflict (store) do nothing;

-- المواعيد (بتتفعّل لما Turso يتوصل):
--   select cron.schedule('amazon_hot',   '* * * * *', $$select public.trigger_collect('amazon_hot')$$);
--   select cron.schedule('amazon_sweep', '* * * * *', $$select public.trigger_collect('amazon')$$);
--   select cron.schedule('amazon_sync',  '* * * * *', $$select net.http_get('https://orood-eg.vercel.app/api/amazon-sync', timeout_milliseconds := 30000)$$);
--   select cron.schedule('amazon_inbox_trim', '*/15 * * * *', $$delete from public.amazon_inbox where created_at < now() - interval '6 hours'$$);
--   update collect_jobs set enabled = true where store in ('amazon_hot', 'amazon');
