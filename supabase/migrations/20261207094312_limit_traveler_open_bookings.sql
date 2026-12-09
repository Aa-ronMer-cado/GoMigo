-- The existing Traveler row lock serializes new requests and preserves idempotent retries.
create or replace function private.create_booking(
  p_amigo_id uuid, p_starts_at timestamptz, p_ends_at timestamptz,
  p_meeting_label text, p_meeting_lat double precision, p_meeting_lng double precision,
  p_notes text, p_request_id uuid
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  booking public.bookings%rowtype;
  quote jsonb;
begin
  -- Serialize retries by traveler before checking the request ID and quote.
  perform from public.profiles where id = actor and role = 'traveler' for update;
  if not found or not exists (
    select from public.verification_submissions where traveler_id = actor and status = 'approved'
  ) then
    raise exception 'An approved ID is required to book.' using errcode = '42501';
  end if;
  select * into booking from public.bookings where traveler_id = actor and request_id = p_request_id;
  if found then
    if row(booking.amigo_id, booking.starts_at, booking.ends_at, booking.meeting_label,
          booking.meeting_lat, booking.meeting_lng, booking.notes)
      is distinct from row(p_amigo_id, p_starts_at, p_ends_at, btrim(p_meeting_label),
                          p_meeting_lat, p_meeting_lng, coalesce(btrim(p_notes), '')) then
      raise exception 'Use a new request ID for changed booking details.';
    end if;
    return to_jsonb(booking) - 'request_id';
  end if;
  if exists (
    select from public.bookings where traveler_id = actor and status in ('pending', 'accepted')
  ) then
    raise exception 'Finish or cancel your ongoing booking before requesting another.' using errcode = 'P0001';
  end if;
  quote := private.quote_booking(p_amigo_id, p_starts_at, p_ends_at);
  insert into public.bookings (
    request_id, traveler_id, amigo_id, starts_at, ends_at, meeting_label, meeting_lat, meeting_lng,
    notes, subtotal_centavos, fee_centavos, total_centavos
  ) values (
    p_request_id, actor, p_amigo_id, p_starts_at, p_ends_at, btrim(p_meeting_label), p_meeting_lat, p_meeting_lng,
    coalesce(btrim(p_notes), ''), (quote ->> 'subtotal_centavos')::integer,
    (quote ->> 'fee_centavos')::integer, (quote ->> 'total_centavos')::integer
  ) returning * into booking;
  return to_jsonb(booking) - 'request_id';
end;
$$;
