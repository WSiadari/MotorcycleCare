-- =====================================================================
-- MotorcycleCare — data uji untuk Testing Scenario
-- Jalankan di Supabase SQL Editor SETELAH schema.sql dan seed.sql.
-- Aman dijalankan berulang: data lama buatan skrip ini dihapus dulu.
--
-- PRASYARAT: tiga akun sudah dibuat lewat aplikasi (Create Account),
-- lalu isi email ketiganya di bagian "PARAMETER" di bawah.
--
-- Tanggal dihitung relatif terhadap hari ini, jadi status komponen
-- tetap benar kapan pun skrip ini dijalankan:
--   Honda Vario 160  -> 1 OVERDUE (Engine Oil), 1 DUE SOON (Brake Pads), sisanya on track
--   Yamaha R15       -> semuanya on track (pembanding motor sehat)
-- =====================================================================

do $$
declare
  -- ============================ PARAMETER: ganti dengan email akun kamu
  owner_email    text := 'wahyusiadarii@gmail.com';
  mechanic_email text := 'm.a.fajrizqo@gmail.com';
  admin_email    text := 'wahyusiadari6@gmail.com';
  -- =====================================================================

  v_owner    uuid;
  v_mechanic uuid;
  v_admin    uuid;
  v_workshop bigint;
  v_vario    uuid;
  v_r15      uuid;
  cat_vario  bigint;
  cat_r15    bigint;
  rec_a      uuid;
  rec_b      uuid;
  rec_c      uuid;
begin
  -- ---------------------------------------------------------------- akun
  select user_id into v_owner    from public.user_accounts where email = owner_email;
  select user_id into v_mechanic from public.user_accounts where email = mechanic_email;
  select user_id into v_admin    from public.user_accounts where email = admin_email;

  if v_owner is null then
    raise exception 'Akun owner % belum ada. Daftar dulu lewat aplikasi.', owner_email;
  end if;
  if v_mechanic is null then
    raise exception 'Akun mechanic % belum ada. Daftar dulu lewat aplikasi.', mechanic_email;
  end if;
  if v_admin is null then
    raise notice 'Akun admin % belum ada - data admin dilewati.', admin_email;
  end if;

  -- pastikan baris peran ada (normalnya dibuat aplikasi saat registrasi)
  insert into public.motorcycle_owners (user_id) values (v_owner) on conflict do nothing;
  insert into public.mechanics (user_id) values (v_mechanic) on conflict do nothing;

  -- mekanik ditempatkan di bengkel pertama bila belum punya
  select workshop_id into v_workshop from public.workshops order by workshop_id limit 1;
  update public.mechanics set workshop_id = v_workshop
   where user_id = v_mechanic and workshop_id is null;

  -- ------------------------------------------------- bersihkan data lama
  delete from public.motorcycles
   where owner_id = v_owner and plate_number in ('B 4521 KXR', 'B 1234 ABC');

  -- ------------------------------------------------------------ katalog
  select catalog_id into cat_vario from public.motorcycle_catalog
   where make = 'Honda' and model = 'Vario 160' and model_year = 2023;
  select catalog_id into cat_r15 from public.motorcycle_catalog
   where make = 'Yamaha' and model = 'R15' and model_year = 2023;

  if cat_vario is null or cat_r15 is null then
    raise exception 'Katalog belum lengkap. Jalankan supabase/seed.sql lebih dulu.';
  end if;

  -- =====================================================================
  -- MOTOR 1 — Honda Vario 160, didaftarkan 10 bulan lalu di 0 km
  -- =====================================================================
  -- Didaftarkan di 0 km: trigger on_motorcycle_created otomatis menulis pembacaan pertama.
  -- Pembacaan berikutnya harus naik, dan tiap pembacaan menaikkan current_odometer sendiri.
  insert into public.motorcycles
    (owner_id, catalog_id, plate_number, current_odometer, odometer_updated_at, created_at)
  values
    (v_owner, cat_vario, 'B 4521 KXR', 0,
     now() - interval '10 months', now() - interval '10 months')
  returning motorcycle_id into v_vario;

  -- pembacaan pertama dibuat trigger dengan recorded_by kosong (auth.uid() null di SQL Editor)
  update public.odometer_readings set recorded_by = v_owner
   where motorcycle_id = v_vario and recorded_by is null;

  insert into public.odometer_readings (motorcycle_id, value_km, recorded_at, recorded_by) values
    (v_vario, 3100, now() - interval '6 months',  v_owner),
    (v_vario, 6200, now() - interval '92 days',   v_mechanic),
    (v_vario, 7400, now() - interval '47 days',   v_owner),
    (v_vario, 8450, now() - interval '1 day',     v_owner);

  -- Servis A: 92 hari lalu @ 6.200 km, di bengkel oleh mekanik
  -- -> Engine Oil (2.000 km / 3 bln) jadi OVERDUE: 2.250 km terpakai (112%)
  insert into public.service_records
    (motorcycle_id, mechanic_id, recorded_by_user_id, service_date, odometer_km, workshop_name)
  values
    (v_vario, v_mechanic, v_mechanic, (current_date - 92), 6200,
     (select name from public.workshops where workshop_id = v_workshop))
  returning record_id into rec_a;

  insert into public.service_record_items (record_id, rule_id, work_description)
  select rec_a, r.rule_id, w.descr
  from (values
    ('engine', 'Replaced engine oil (0.8 L)'),
    ('air',    'Replaced air filter element'),
    ('spark',  'Replaced spark plug (NGK)')
  ) as w(key, descr)
  join public.maintenance_rules r
    on r.catalog_id = cat_vario and r.component_key = w.key;

  -- Servis B: 47 hari lalu @ 7.400 km, dikerjakan sendiri (tanpa bengkel)
  insert into public.service_records
    (motorcycle_id, mechanic_id, recorded_by_user_id, service_date, odometer_km, workshop_name)
  values
    (v_vario, null, v_owner, (current_date - 47), 7400, null)
  returning record_id into rec_b;

  insert into public.service_record_items (record_id, rule_id, work_description)
  select rec_b, r.rule_id, 'Replaced gear oil (120 ml)'
  from public.maintenance_rules r
  where r.catalog_id = cat_vario and r.component_key = 'gear';

  -- Brake Pads sengaja tidak pernah diservis:
  -- 10 dari 12 bulan sejak pendaftaran = 83% -> DUE SOON

  -- =====================================================================
  -- MOTOR 2 — Yamaha R15, dibeli bekas, didaftarkan ~5,7 bulan lalu
  -- =====================================================================
  -- dibeli bekas: didaftarkan di 12.000 km (trigger menulis pembacaan pertamanya)
  insert into public.motorcycles
    (owner_id, catalog_id, plate_number, current_odometer, odometer_updated_at, created_at)
  values
    (v_owner, cat_r15, 'B 1234 ABC', 12000,
     now() - interval '174 days', now() - interval '174 days')
  returning motorcycle_id into v_r15;

  update public.odometer_readings set recorded_by = v_owner
   where motorcycle_id = v_r15 and recorded_by is null;

  insert into public.odometer_readings (motorcycle_id, value_km, recorded_at, recorded_by) values
    (v_r15, 15100, now() - interval '26 days',  v_mechanic),
    (v_r15, 15800, now() - interval '2 days',   v_owner);

  -- Servis C: 26 hari lalu @ 15.100 km, di bengkel kedua
  insert into public.service_records
    (motorcycle_id, mechanic_id, recorded_by_user_id, service_date, odometer_km, workshop_name)
  values
    (v_r15, v_mechanic, v_mechanic, (current_date - 26), 15100,
     coalesce((select name from public.workshops order by workshop_id offset 1 limit 1),
              (select name from public.workshops where workshop_id = v_workshop)))
  returning record_id into rec_c;

  insert into public.service_record_items (record_id, rule_id, work_description)
  select rec_c, r.rule_id, w.descr
  from (values
    ('engine', 'Replaced engine oil (1.0 L)'),
    ('chain',  'Cleaned and lubricated drive chain')
  ) as w(key, descr)
  join public.maintenance_rules r
    on r.catalog_id = cat_r15 and r.component_key = w.key;

  -- =====================================================================
  -- Antrean kerja mekanik dan ulasan (layar Mechanic)
  -- =====================================================================
  delete from public.service_jobs where mechanic_id = v_mechanic;
  insert into public.service_jobs (motorcycle_id, mechanic_id, note, status, created_at) values
    (v_vario, v_mechanic, 'Engine oil overdue, minta dicek sekalian rem depan', 'waiting',
     now() - interval '2 hours'),
    (v_r15,   v_mechanic, 'Servis rutin, cek tekanan ban',                      'inProgress',
     now() - interval '1 day'),
    (v_vario, v_mechanic, 'Ganti oli gardan',                                   'done',
     now() - interval '47 days');

  delete from public.reviews where mechanic_id = v_mechanic and owner_id = v_owner;
  insert into public.reviews (mechanic_id, owner_id, rating, comment, created_at) values
    (v_mechanic, v_owner, 5, 'Pengerjaan rapi dan cepat, dijelaskan juga kondisi motornya.',
     now() - interval '40 days');

  -- =====================================================================
  -- Riwayat aktivitas (dasbor Admin)
  -- =====================================================================
  if v_admin is not null then
    delete from public.activity_logs where title like '[data uji]%';
    insert into public.activity_logs (actor_id, title, subtitle, icon, created_at) values
      (v_owner,    '[data uji] Motorcycle registered', 'Honda Vario 160 · B 4521 KXR', 'bike',
       now() - interval '10 months'),
      (v_mechanic, '[data uji] Service recorded',      'Engine Oil, Air Filter, Spark Plug', 'wrench',
       now() - interval '92 days'),
      (v_owner,    '[data uji] Odometer updated',      '8.450 km · B 4521 KXR', 'gauge',
       now() - interval '1 day');
  end if;

  raise notice 'Selesai. Vario: % | R15: %', v_vario, v_r15;
end $$;

-- ===================== verifikasi: status tiap komponen =====================
-- Dasar perhitungan sama seperti aplikasi: servis terakhir komponen itu, atau bila belum
-- pernah diservis, pembacaan odometer pertama (saat motor didaftarkan) dan tanggal daftar.
with base as (
  select m.motorcycle_id,
         m.plate_number,
         m.current_odometer,
         m.created_at,
         m.catalog_id,
         (select o.value_km from public.odometer_readings o
           where o.motorcycle_id = m.motorcycle_id
           order by o.recorded_at limit 1) as start_km
  from public.motorcycles m
  where m.plate_number in ('B 4521 KXR', 'B 1234 ABC')
), calc as (
  select b.plate_number,
         r.component_name,
         r.interval_km,
         r.interval_months,
         coalesce(last.odometer_km, b.start_km)              as from_km,
         coalesce(last.service_date::timestamptz, b.created_at) as from_at,
         b.current_odometer,
         greatest(
           100.0 * (b.current_odometer - coalesce(last.odometer_km, b.start_km)) / r.interval_km,
           100.0 * extract(epoch from (now() - coalesce(last.service_date::timestamptz, b.created_at)))
             / (r.interval_months * 30.44 * 86400)
         ) as used
  from base b
  join public.maintenance_rules r on r.catalog_id = b.catalog_id
  left join lateral (
    select sr.service_date, sr.odometer_km
    from public.service_records sr
    join public.service_record_items si on si.record_id = sr.record_id and si.rule_id = r.rule_id
    where sr.motorcycle_id = b.motorcycle_id
    order by sr.service_date desc
    limit 1
  ) last on true
)
select plate_number,
       component_name,
       from_km || ' km -> ' || current_odometer || ' km' as km_range,
       round(used) as used_percent,
       case when used >= 100 then 'OVERDUE'
            when used >= 80  then 'DUE SOON'
            else 'on track' end as status
from calc
order by plate_number, component_name;
