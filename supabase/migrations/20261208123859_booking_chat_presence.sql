create table private.booking_chat_presence (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  seen_at timestamptz not null
);

alter table private.booking_chat_presence enable row level security;
revoke all on private.booking_chat_presence from public, anon, authenticated;

create function private.publish_booking_chat_presence()
returns void
language sql security definer set search_path = ''
as $$
  insert into private.booking_chat_presence (user_id, seen_at)
  select id, statement_timestamp()
  from public.profiles
  where id = (select auth.uid()) and role in ('traveler', 'amigo')
  on conflict (user_id) do update set seen_at =
    greatest(booking_chat_presence.seen_at, excluded.seen_at);
$$;

create function private.online_booking_chat_peers(p_booking_ids uuid[])
returns uuid[]
language sql stable security definer set search_path = ''
as $$
  select coalesce(array_agg(b.id), '{}'::uuid[])
  from public.bookings b
  left join private.amigo_accounts a on a.amigo_id = b.amigo_id
  join private.booking_chat_presence p
    on p.user_id = case
      when b.traveler_id = (select auth.uid()) then a.user_id
      else b.traveler_id
    end
  where b.id = any(p_booking_ids)
    and b.status in ('accepted', 'completed')
    and (b.traveler_id = (select auth.uid())
         or b.amigo_id = (select private.my_amigo_id()))
    and p.seen_at > statement_timestamp() - interval '35 seconds';
$$;

create function public.publish_booking_chat_presence()
returns void
language sql security invoker set search_path = ''
as $$
  select private.publish_booking_chat_presence();
$$;

create function public.online_booking_chat_peers(p_booking_ids uuid[])
returns uuid[]
language sql stable security invoker set search_path = ''
as $$
  select private.online_booking_chat_peers(p_booking_ids);
$$;

revoke all on function private.publish_booking_chat_presence(),
  private.online_booking_chat_peers(uuid[]), public.publish_booking_chat_presence(),
  public.online_booking_chat_peers(uuid[]) from public, anon, authenticated, service_role;
grant execute on function private.publish_booking_chat_presence(),
  private.online_booking_chat_peers(uuid[]), public.publish_booking_chat_presence(),
  public.online_booking_chat_peers(uuid[]) to authenticated;
