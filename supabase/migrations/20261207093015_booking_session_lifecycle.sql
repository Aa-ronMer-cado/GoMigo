-- Publish the effective session state on the booking feed used by both apps.
alter table public.bookings add column session_started_at timestamptz;

update public.bookings as booking
set session_started_at = trip.started_at
from public.booking_sessions as trip
where booking.id = trip.booking_id;

create or replace function private.start_booking_session(p_booking_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  booking public.bookings%rowtype := private.booking_for_participant(p_booking_id);
  trip public.booking_sessions%rowtype;
begin
  select * into trip from public.booking_sessions where booking_id = p_booking_id;
  if found then
    return to_jsonb(trip);
  end if;
  if booking.status <> 'accepted' or booking.payment_status <> 'paid' or
    now() < booking.starts_at - interval '15 minutes' or now() >= booking.ends_at then
    raise exception 'A paid booking can start 15 minutes before its scheduled time.';
  end if;

  insert into public.booking_sessions (booking_id) values (p_booking_id) returning * into trip;
  update public.bookings set session_started_at = trip.started_at where id = p_booking_id;
  return to_jsonb(trip);
end;
$$;

create or replace function private.cancel_booking(p_booking_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  booking public.bookings%rowtype := private.booking_for_participant(p_booking_id);
begin
  if booking.status = 'cancelled' then
    return to_jsonb(booking) - 'request_id';
  end if;
  if booking.status not in ('pending', 'accepted') or booking.session_started_at is not null then
    raise exception 'This booking can no longer be cancelled.';
  end if;
  if booking.payment_status = 'paid' then
    raise exception 'Contact GoMigo support about cancelling a paid booking.';
  end if;
  if booking.payment_status = 'pending' or exists (
    select from payments_private.checkout_attempts
    where booking_id = booking.id and status in ('pending', 'failed')
  ) then
    raise exception 'Cancel the open checkout before cancelling the booking.';
  end if;

  if booking.status = 'accepted' then
    update public.booking_locations set latitude = null, longitude = null, updated_at = clock_timestamp()
    where booking_id = p_booking_id;
    update public.booking_route_recordings set enabled = false, updated_at = clock_timestamp()
    where booking_id = p_booking_id and enabled;
  end if;
  update public.bookings set status = 'cancelled'
  where id = p_booking_id returning * into booking;
  return to_jsonb(booking) - 'request_id';
end;
$$;
