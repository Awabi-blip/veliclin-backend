-- Active: 1786733926332@@127.0.0.1@5433@veliclin_database
alter table clinics enable row level security;

create or replace function staff_exists_for_clinics_view(f_clinic_id uuid)
returns boolean
language sql stable security definer
as $$
    select
    exists (
        select 1 from staffs_in_clinics as sic where 
        sic.staff_id = nullif(
            current_setting('myapp.user_id', true), '')::uuid
        and sic.clinic_id = f_clinic_id
    )
$$;

create policy owners_and_staffs_view_clinics on clinics
for select 
using (
    owner_id = nullif(current_setting('myapp.user_id', true),
    '')::uuid
    
    staff_exists_for_clinics_view(clinics.clinic_id)
)



