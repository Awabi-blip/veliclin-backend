-- Active: 1795916666771@@ep-divine-rain-bggzzadx-pooler.c-9.eu-central-1.aws.neon.tech@5432@neondb@public
ALTER TABLE patients_information ENABLE ROW LEVEL SECURITY;

create or replace function is_doctor_in_clinic_with_both_visibility_checks(f_clinic_id uuid, f_added_by uuid)
returns boolean
language sql stable security definer
as $$ 
    select
    exists (
        select 1 from staffs_in_clinics, clinics 
        where f_clinic_id   = staffs_in_clinics.clinic_id 
        and   f_clinic_id   = clinics.clinic_id
        and staffs_in_clinics.staff_id     = NULLIF(current_setting('myapp.user_id', true), '')::uuid
        and staffs_in_clinics.staff_role   = 'Doctor'::e_staff_role
        and staffs_in_clinics.is_active    = true
        and clinics.all_visibility         = true
    )
    or
    exists (
        select 1 from staffs_in_clinics, clinics
        where f_clinic_id = staffs_in_clinics.clinic_id 
        and   f_clinic_id = clinics.clinic_id
        and staffs_in_clinics.staff_id    = NULLIF(current_setting('myapp.user_id', true), '')::uuid
        and staffs_in_clinics.staff_role  = 'Doctor'::e_staff_role
        and staffs_in_clinics.is_active   = true
        and clinics.all_visibility        = false
        and f_added_by                    = NULLIF(current_setting('myapp.user_id', true), '')::uuid
    );
$$;

select * from patients_information;
select * from patients_in_clinics;

create or replace function is_referred_doctor(f_patient_id uuid)
returns boolean 
language sql stable security definer
as $$

    select
    exists (
        select 1 from referrals, staffs_in_clinics where
        staffs_in_clinics.staff_id       = referrals.reffered_to
        and referrals.patient_id         = f_patient_id
        and referrals.reffered_to        = NULLIF(current_setting('myapp.user_id', true), '')::uuid
        and staffs_in_clinics.staff_role = 'Doctor'::e_staff_role
        and staffs_in_clinics.is_active   = true

    );
$$;

create or replace function is_appointment_sharing_doctor(f_patient_id uuid)
returns boolean
language sql stable security definer
as $$
    select
    exists (
        select 1 from appointments
        where appointments.patient_id         = f_patient_id
        and   appointments.doctor_id          = NULLIF(current_setting('myapp.user_id', true), '')::uuid
    );
$$;

create or replace function staff_exists_in_clinic(f_clinic_id uuid)
returns boolean
language sql stable security definer
as $$

    select 
    exists (
        select 1
        from staffs_in_clinics
        where f_clinic_id = staffs_in_clinics.clinic_id
        and staffs_in_clinics.staff_id = NULLIF(current_setting('myapp.user_id', true), '')::uuid
        and staffs_in_clinics.staff_role in ('Doctor'::e_staff_role, 'Manager'::e_staff_role,
        'Receptionist'::e_staff_role)
        and staffs_in_clinics.is_active   = true

    );
$$;


create policy clinic_doctor_view_their_patients 
on patients_information
for select to public 
using (
   is_doctor_in_clinic_with_both_visibility_checks(patients_information.clinic_id, patients_information.added_by)
   or
   is_referred_doctor(patients_information.patient_id)
   or 
   is_appointment_sharing_doctor(patients_information.patient_id)

);


create policy clinic_doctor_insert_their_patients 
on patients_information
for insert to public 
with check (

   is_doctor_in_clinic_with_both_visibility_checks(patients_information.clinic_id, patients_information.added_by)
   or
   is_referred_doctor(patients_information.patient_id)
   or 
   is_appointment_sharing_doctor(patients_information.patient_id)

);


create policy clinic_doctor_update_their_patients 
on patients_information
for update to public 
using (
   is_doctor_in_clinic_with_both_visibility_checks(patients_information.clinic_id, patients_information.added_by)
   or
   is_referred_doctor(patients_information.patient_id)
   or 
   is_appointment_sharing_doctor(patients_information.patient_id)
);


create policy clinic_staff_delete_their_patients 
on patients_information
for delete to public 
using (
   is_doctor_in_clinic_with_both_visibility_checks(patients_information.clinic_id, patients_information.added_by)
   or
   is_referred_doctor(patients_information.patient_id)
   or 
   is_appointment_sharing_doctor(patients_information.patient_id)
   or
   staff_exists_in_clinic(patients_information.clinic_id)
);


create or replace function test_select_patient_info_added_by_same_doc_all_vis_true_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        1::bigint,
        'Successfully saw patient information as the same doc who added it, clinic all_visibility false'
    );
end;
$$ language plpgsql;


create or replace function test_insert_patient_info_added_by_same_doc_all_vis_true_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next lives_ok(
        $q$ call add_patients_data(
                '01a08548-fefd-70e6-b7ed-a76791a58a3f'::UUID,
                'ASD'::e_neurotype,
                'A+'::e_blood_type,
                181.1,
                100.00,
                'test note');
        $q$,
        'Insert ran without error as the same doc who added the patient, clinic all_visibility false'
    );

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08548-fefd-70e6-b7ed-a76791a58a3f'::uuid),
        1::bigint,
        'Successfully inserted patient information as the same doc who added it, clinic all_visibility false'
    );
end;
$$ language plpgsql;


create or replace function test_update_patient_info_added_by_same_doc_all_vis_true_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next lives_ok(
        $q$ update patients_information
            set note = 'updated note'
            where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid;
        $q$,
        'Update ran without error as the same doc who added the patient, clinic all_visibility false'
    );

    return next is(
        (select note from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        'updated note',
        'Successfully updated patient information as the same doc who added it, clinic all_visibility false'
    );
end;
$$ language plpgsql;


create or replace function test_delete_patient_info_added_by_same_doc_all_vis_true_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next lives_ok(
        $q$ delete from patients_information
            where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid;
        $q$,
        'Delete ran without error as the same doc who added the patient, clinic all_visibility false'
    );

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        0::bigint,
        'Successfully deleted patient information as the same doc who added it, clinic all_visibility false'
    );
end;
$$ language plpgsql;


create or replace function test_select_patient_info_diff_doc_all_vis_true_ok()
returns setof text as $$
begin
                                          -- other doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a1e4a8-2cdc-7f1c-a7a4-2b2aad443187', true);

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        1::bigint,
        'Successfully saw patient information as a different doc of the same clinic, clinic all_visibility true'
    );
end;
$$ language plpgsql;


create or replace function test_insert_patient_info_diff_doc_all_vis_true_ok()
returns setof text as $$
begin
                                          -- other doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a1e4a8-2cdc-7f1c-a7a4-2b2aad443187', true);

    return next lives_ok(
        $q$ call add_patients_data(
                '01a08548-fefd-70e6-b7ed-a76791a58a3f'::UUID,
                'ASD'::e_neurotype,
                'A+'::e_blood_type,
                181.1,
                100.00,
                'other doc note');
        $q$,
        'Insert ran without error as a different doc of the same clinic, clinic all_visibility true'
    );

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08548-fefd-70e6-b7ed-a76791a58a3f'::uuid),
        1::bigint,
        'Successfully inserted patient information as a different doc of the same clinic, clinic all_visibility true'
    );
end;
$$ language plpgsql;


create or replace function test_update_patient_info_diff_doc_all_vis_true_ok()
returns setof text as $$
begin
                                          -- other doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a1e4a8-2cdc-7f1c-a7a4-2b2aad443187', true);

    return next lives_ok(
        $q$ update patients_information
            set note = 'other doc note'
            where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid;
        $q$,
        'Update ran without error as a different doc of the same clinic, clinic all_visibility true'
    );

    return next is(
        (select note from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        'other doc note',
        'Successfully updated patient information as a different doc of the same clinic, clinic all_visibility true'
    );
end;
$$ language plpgsql;

create or replace function test_delete_patient_info_diff_doc_all_vis_true_ok()
returns setof text as $$
begin
                                          -- other doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a1e4a8-2cdc-7f1c-a7a4-2b2aad443187', true);

    return next lives_ok(
        $q$ delete from patients_information
            where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid;
        $q$,
        'Delete ran without error as a different doc of the same clinic, clinic all_visibility true'
    );

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        0::bigint,
        'Successfully deleted patient information as a different doc of the same clinic, clinic all_visibility true'
    );
end;
$$ language plpgsql;


create or replace function test_select_patient_by_manager_same_clinic_notok()
returns setof text as $$
begin
                                          -- manager of Test Clinic 1
    perform set_config('myapp.user_id', '01a1a115-9b56-7f9b-a1cb-2a347933aa2f', true);

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        0::bigint,
        'Successfully hid patient information from the manager of the same clinic'
    );
end;
$$ language plpgsql;


create or replace function test_insert_patient_by_manager_same_clinic_notok()
returns setof text as $$
begin
                                          -- manager of Test Clinic 1
    perform set_config('myapp.user_id', '01a1a115-9b56-7f9b-a1cb-2a347933aa2f', true);

    return next throws_ok(
        $q$ call add_patients_data(
                '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::UUID,
                'ASD'::e_neurotype,
                'A+'::e_blood_type,
                181.1,
                100.00,
                'manager note');
        $q$,
        '42501',
        'new row violates row-level security policy for table "patients_information"',
        'Successfully rejected the manager of the same clinic inserting patient information'
    );
end;
$$ language plpgsql;


create or replace function test_select_patient_by_doctor_other_clinic_notok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next is(
        (select count(*) from patients_information
         where clinic_id = '01a06173-6dbf-7314-937e-1386bc4fe707'::uuid), -- clinic id of test clinic
        0::bigint,
        'Successfully hid patient information of Test Clinic 1 from the doctor of Test Clinic 2'
    );
end;
$$ language plpgsql;


create or replace function test_update_patient_by_manager_same_clinic_notok()
returns setof text as $$
begin
                                          -- manager of Test Clinic 1
    perform set_config('myapp.user_id', '01a1a115-9b56-7f9b-a1cb-2a347933aa2f', true);

    return next lives_ok(
        $q$ update patients_information
            set note = 'manager note'
            where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid;
        $q$,
        'Update ran without error as the manager of the same clinic'
    );

                                          -- doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid
         and   note = 'manager note'),
        0::bigint,
        'Successfully kept the manager of the same clinic from updating patient information'
    );
end;
$$ language plpgsql;

create or replace function test_delete_patient_by_manager_same_clinic_ok()
returns setof text as $$
begin
                                          -- manager of Test Clinic 1
    perform set_config('myapp.user_id', '01a1a115-9b56-7f9b-a1cb-2a347933aa2f', true);

    return next lives_ok(
        $q$ delete from patients_information
            where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid;
        $q$,
        'Delete ran without error as the manager of the same clinic'
    );

                                          -- doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        0::bigint,
        'Successfully deleted patient information as the manager of the same clinic'
    );
end;
$$ language plpgsql;

create or replace function test_insert_patient_by_doctor_other_clinic_notok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);
    
    -- Trouble shooting star, patient in test clinic 1
    return next throws_ok(
        $q$ call add_patients_data(
                '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::UUID, 
                'ASD'::e_neurotype,
                'A+'::e_blood_type,
                181.1,
                100.00,
                'hacked note');
        $q$,
        'P2001',
        'the patient does not exist',
        'Successfully rejected the doctor of Test Clinic 2 adding data for a patient of Test Clinic 1'
    );       

end;
$$ language plpgsql;

create or replace function test_update_patient_by_doctor_other_clinic_notok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next lives_ok(
        $q$ update patients_information
            set note = 'hacked note'
            where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid;
        $q$,
        'Update ran without error as the doctor of Test Clinic 2'
    );

                                          -- doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid
         and   note = 'hacked note'),
        0::bigint,
        'Successfully kept the doctor of Test Clinic 2 from updating patient information of Test Clinic 1'
    );
end;
$$ language plpgsql;

set role postgres;
SELECT schema public;

create or replace function test_delete_patient_by_doctor_other_clinic_notok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next lives_ok(
        $q$ delete from patients_information
            where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid;
        $q$,
        'Delete ran without error as the doctor of Test Clinic 2'
    );

                                          -- doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        1::bigint,
        'Successfully kept the doctor of Test Clinic 2 from deleting patient information of Test Clinic 1'
    );
end;
$$ language plpgsql;

create or replace function test_delete_patient_by_receptionist_other_clinic_notok()
returns setof text as $$
begin
                                          -- receptionist of Test Clinic 2
    perform set_config('myapp.user_id', '01a1bb74-c6e4-712b-92b3-ac2a735429fd', true);

    return next lives_ok(
        $q$ delete from patients_information
            where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid;
        $q$,
        'Delete ran without error as the receptionist of Test Clinic 2'
    );

                                          -- doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        1::bigint,
        'Successfully kept the receptionist of Test Clinic 2 from deleting patient information of Test Clinic 1'
    );
end;
$$ language plpgsql;

select * from patients_in_clinics where clinic_id = '01a1bb6e-5a01-7880-82b7-0bc2ef4583fc'

create or replace function test_select_patient_info_added_by_same_doc_all_vis_false_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid),
        1::bigint,
        'Successfully saw patient information as the same doc who added it, clinic all_visibility false'
    );
end;
$$ language plpgsql;

create or replace function test_insert_patient_info_added_by_same_doc_all_vis_false_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next lives_ok(
        $q$ call add_patients_data(
                '01a1ec57-1261-7177-8481-4187d1ffb97a'::UUID,
                'ASD'::e_neurotype,
                'A+'::e_blood_type,
                181.1,
                100.00,
                'test note');
        $q$,
        'Insert ran without error as the same doc who added the patient, clinic all_visibility false'
    );

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid),
        1::bigint,
        'Successfully inserted patient information as the same doc who added it, clinic all_visibility false'
    );
end;
$$ language plpgsql;

create or replace function test_update_patient_info_added_by_same_doc_all_vis_false_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next lives_ok(
        $q$ update patients_information
            set note = 'updated note'
            where patient_id = '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid;
        $q$,
        'Update ran without error as the same doc who added the patient, clinic all_visibility false'
    );

    return next is(
        (select note from patients_information
         where patient_id = '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid),
        'updated note',
        'Successfully updated patient information as the same doc who added it, clinic all_visibility false'
    );
end;
$$ language plpgsql;

create or replace function test_delete_patient_info_added_by_same_doc_all_vis_false_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next lives_ok(
        $q$ delete from patients_information
            where patient_id = '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid;
        $q$,
        'Delete ran without error as the same doc who added the patient, clinic all_visibility false'
    );

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid),
        0::bigint,
        'Successfully deleted patient information as the same doc who added it, clinic all_visibility false'
    );
end;
$$ language plpgsql;

create or replace function test_select_patient_info_diff_doc_all_vis_false_notok()
returns setof text as $$
begin
                                          -- other doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1e4a9-6f44-79fc-9a20-3203401ef87e', true);

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid),
        0::bigint,
        'Successfully hid patient information from a different doc of the same clinic, clinic all_visibility false'
    );
end;
$$ language plpgsql;

create or replace function test_insert_patient_info_diff_doc_all_vis_false_notok()
returns setof text as $$
begin
                                          -- other doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1e4a9-6f44-79fc-9a20-3203401ef87e', true);

    return next throws_ok(
        $q$ call add_patients_data(
                '01a1ec57-1261-7177-8481-4187d1ffb97a'::UUID,
                'ASD'::e_neurotype,
                'A+'::e_blood_type,
                181.1,
                100.00,
                'other doc note');
        $q$,
        '42501',
        'new row violates row-level security policy for table "patients_information"',
        'Successfully rejected a different doc of the same clinic inserting patient information, clinic all_visibility false'
    );
end;
$$ language plpgsql;

create or replace function test_update_patient_info_diff_doc_all_vis_false_notok()
returns setof text as $$
begin
                                          -- other doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1e4a9-6f44-79fc-9a20-3203401ef87e', true);

    return next lives_ok(
        $q$ update patients_information
            set note = 'other doc note'
            where patient_id = '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid;
        $q$,
        'Update ran without error as a different doc of the same clinic'
    );

                                          -- doctor of Test Clinic 2, added the patient
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid
         and   note = 'other doc note'),
        0::bigint,
        'Successfully kept a different doc of the same clinic from updating patient information, clinic all_visibility false'
    );
end;
$$ language plpgsql;

create or replace function test_delete_patient_info_diff_doc_all_vis_false_ok()
returns setof text as $$
begin
                                          -- other doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1e4a9-6f44-79fc-9a20-3203401ef87e', true);

    return next lives_ok(
        $q$ delete from patients_information
            where patient_id = '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid;
        $q$,
        'Delete ran without error as a different doc of the same clinic'
    );

                                          -- doctor of Test Clinic 2, added the patient
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid),
        0::bigint,
        'Successfully deleted patient information as a different doc of the same clinic, clinic all_visibility false'
    );
end;
$$ language plpgsql;

# write tests that allow to check for referred doctors!

select * from clinics where clinic_name like '%Test Clinic%';

select * from staffs_in_clinics where clinic_id = '01a1bb6e-5a01-7880-82b7-0bc2ef4583fc';

