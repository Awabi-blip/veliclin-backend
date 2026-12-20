-- Active: 1795916666771@@ep-divine-rain-bggzzadx-pooler.c-9.eu-central-1.aws.neon.tech@5432@neondb@public


create policy doctors_manage_prescriptions 
on patient_prescriptions for all to public 
using (
   --for most cases this would be true
   is_appointment_sharing_doctor(patient_prescriptions.patient_id)
)

create or replace function test_select_prescription_written_by_same_doc_all_vis_true_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 1, wrote the prescription, also owns the patient
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next is(
        (select count(*) from patient_prescriptions
         where prescription_id = 1),
        1::bigint,
        'Successfully saw the prescription as the doc who wrote it, clinic all_visibility true'
    );
end;
$$ language plpgsql;


create or replace function test_insert_prescription_written_by_same_doc_all_vis_true_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 1, also owns the patient
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next lives_ok(
        $q$ insert into patient_prescriptions (
                appointment_id, patient_id, doctor_id, doctor_role, clinic_id,
                medication, potency, frequency, end_date)
            values (
                27,
                '01a08548-fefd-70e6-b7ed-a76791a58a3f'::uuid,  -- patient 2
                '01a07759-3b0e-7c2a-980d-fe8ee75586d3'::uuid,
                'Doctor'::e_staff_role,
                '01a06173-6dbf-7314-937e-1386bc4fe707'::uuid,  -- Test Clinic 1
                'insert test medication', '500mg', '2 times a day',
                current_date + 7);
        $q$,
        'Insert ran without error as the doc who wrote the prescription, clinic all_visibility true'
    );

    return next is(
        (select count(*) from patient_prescriptions
         where medication = 'insert test medication'),
        1::bigint,
        'Successfully inserted the prescription as the doc who wrote it, clinic all_visibility true'
    );
end;
$$ language plpgsql;

create or replace function test_update_prescription_written_by_same_doc_all_vis_true_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 1, wrote the prescription
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next lives_ok(
        $q$ update patient_prescriptions
            set frequency = 'updated frequency'
            where prescription_id = 1;
        $q$,
        'Update ran without error as the doc who wrote the prescription, clinic all_visibility true'
    );

    return next is(
        (select frequency from patient_prescriptions
         where prescription_id = 1),
        'updated frequency',
        'Successfully updated the prescription as the doc who wrote it, clinic all_visibility true'
    );
end;
$$ language plpgsql;


create or replace function test_delete_prescription_written_by_same_doc_all_vis_true_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 1, wrote the prescription
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next lives_ok(
        $q$ delete from patient_prescriptions
            where prescription_id = 1;
        $q$,
        'Delete ran without error as the doc who wrote the prescription, clinic all_visibility true'
    );

    return next is(
        (select count(*) from patient_prescriptions
         where prescription_id = 1),
        0::bigint,
        'Successfully deleted the prescription as the doc who wrote it, clinic all_visibility true'
    );
end;
$$ language plpgsql;


create or replace function test_select_prescription_diff_doc_all_vis_true_notok()
returns setof text as $$
begin
                                          -- other doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a1e4a8-2cdc-7f1c-a7a4-2b2aad443187', true);

    return next is(
        (select count(*) from patient_prescriptions
         where prescription_id = 1),
        0::bigint,
        'Successfully hid the prescription from a different doc of the same clinic, clinic all_visibility true'
    );
end;
$$ language plpgsql;

create or replace function test_insert_prescription_diff_doc_all_vis_true_notok()
returns setof text as $$
begin
                                          -- other doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a1e4a8-2cdc-7f1c-a7a4-2b2aad443187', true);

    return next throws_ok(
        $q$ insert into patient_prescriptions (
                appointment_id, patient_id, doctor_id, doctor_role, clinic_id, added_by,
                medication, potency, frequency, end_date)
            values (
                27,
                '01a08548-fefd-70e6-b7ed-a76791a58a3f'::uuid,  -- patient 2
                '01a07759-3b0e-7c2a-980d-fe8ee75586d3'::uuid,  -- first doctor, owns appointment 27
                'Doctor'::e_staff_role,
                '01a06173-6dbf-7314-937e-1386bc4fe707'::uuid,  -- Test Clinic 1
                '01a1e4a8-2cdc-7f1c-a7a4-2b2aad443187'::uuid,  -- added_by: the other doctor, logged in
                'other doc medication', '500mg', '2 times a day',
                current_date + 7);
        $q$,
        '42501',
        'new row violates row-level security policy for table "patient_prescriptions"',
        'Successfully rejected a different doc of the same clinic inserting a prescription, clinic all_visibility true'
    );
end;
$$ language plpgsql;

create or replace function test_proc_add_prescription_mismatched_patient_notok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 1, owns appointment 27
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next throws_ok(
        $q$ call add_prescriptions(
                27,                                             -- appointment 27, belongs to patient 2
                '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid,   -- patient 1, not the appointment's patient
                'mismatch test', '500mg', '2 times a day',
                current_date + 7,
                null);
        $q$,
        '23503',
        null,
        'Successfully rejected a prescription whose patient does not match the appointment patient'
    );
end;
$$ language plpgsql;

create or replace function test_select_prescription_by_manager_same_clinic_notok()
returns setof text as $$
begin
                                          -- manager of Test Clinic 1
    perform set_config('myapp.user_id', '01a1a115-9b56-7f9b-a1cb-2a347933aa2f', true);

    return next is(
        (select count(*) from patient_prescriptions
         where prescription_id = 1),
        0::bigint,
        'Successfully hid the prescription from the manager of the same clinic'
    );
end;
$$ language plpgsql;


create or replace function test_insert_prescription_by_manager_same_clinic_notok()
returns setof text as $$
begin
                                          -- manager of Test Clinic 1
    perform set_config('myapp.user_id', '01a1a115-9b56-7f9b-a1cb-2a347933aa2f', true);

    return next throws_ok(
        $q$ insert into patient_prescriptions (
                appointment_id, patient_id, doctor_id, doctor_role, clinic_id, added_by,
                medication, potency, frequency, end_date)
            values (
                27,
                '01a08548-fefd-70e6-b7ed-a76791a58a3f'::uuid,  -- patient 2
                '01a07759-3b0e-7c2a-980d-fe8ee75586d3'::uuid,  -- first doctor, owns appointment 27
                'Doctor'::e_staff_role,
                '01a06173-6dbf-7314-937e-1386bc4fe707'::uuid,  -- Test Clinic 1
                '01a1a115-9b56-7f9b-a1cb-2a347933aa2f'::uuid,  -- added_by: the manager, logged in
                'manager medication', '500mg', '2 times a day',
                current_date + 7);
        $q$,
        '42501',
        'new row violates row-level security policy for table "patient_prescriptions"',
        'Successfully rejected the manager of the same clinic inserting a prescription'
    );
end;
$$ language plpgsql;


create or replace function test_select_prescription_by_doctor_other_clinic_notok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next is(
        (select count(*) from patient_prescriptions
         where prescription_id = 1),  -- prescription in Test Clinic 1
        0::bigint,
        'Successfully hid the prescription of Test Clinic 1 from the doctor of Test Clinic 2'
    );
end;
$$ language plpgsql;

create or replace function test_insert_prescription_by_doctor_other_clinic_notok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next throws_ok(
        $q$ insert into patient_prescriptions (
                appointment_id, patient_id, doctor_id, doctor_role, clinic_id, added_by,
                medication, potency, frequency, end_date)
            values (
                27,
                '01a08548-fefd-70e6-b7ed-a76791a58a3f'::uuid,  -- patient 2, Test Clinic 1
                '01a07759-3b0e-7c2a-980d-fe8ee75586d3'::uuid,  -- first doctor of Test Clinic 1, owns appointment 27
                'Doctor'::e_staff_role,
                '01a06173-6dbf-7314-937e-1386bc4fe707'::uuid,  -- Test Clinic 1
                '01a1bb72-d005-7939-9cbf-98bf8f28481f'::uuid,  -- added_by: doctor of Test Clinic 2, logged in
                'cross clinic medication', '500mg', '2 times a day',
                current_date + 7);
        $q$,
        '42501',
        'new row violates row-level security policy for table "patient_prescriptions"',
        'Successfully rejected the doctor of Test Clinic 2 inserting a prescription into Test Clinic 1'
    );
end;
$$ language plpgsql;


create or replace function test_select_prescription_written_by_same_doc_all_vis_false_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 2, wrote the prescription
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next is(
        (select count(*) from patient_prescriptions
         where prescription_id = 3),  -- seed prescription of patient 4, Test Clinic 2
        1::bigint,
        'Successfully saw the prescription as the doc who wrote it and owns the patient, clinic all_visibility false'
    );
end;
$$ language plpgsql;


create or replace function test_insert_prescription_written_by_same_doc_all_vis_false_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1bb72-d005-7939-9cbf-98bf8f28481f', true);

    return next lives_ok(
        $q$ insert into patient_prescriptions (
                appointment_id, patient_id, doctor_id, doctor_role, clinic_id, added_by,
                medication, potency, frequency, end_date)
            values (
                35,
                '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid,  -- patient 4
                '01a1bb72-d005-7939-9cbf-98bf8f28481f'::uuid,  -- doctor of Test Clinic 2, owns appointment 35
                'Doctor'::e_staff_role,
                '01a1bb6e-5a01-7880-82b7-0bc2ef4583fc'::uuid,  -- Test Clinic 2
                '01a1bb72-d005-7939-9cbf-98bf8f28481f'::uuid,  -- added_by: same doctor, logged in
                'insert test medication TC2', '500mg', '2 times a day',
                current_date + 7);
        $q$,
        'Insert ran without error as the doc who wrote the prescription and the doc who owns the patient, clinic all_visibility false'
    );

    return next is(
        (select count(*) from patient_prescriptions
         where medication = 'insert test medication TC2'),
        1::bigint,
        'Successfully inserted the prescription as the doc who wrote it, clinic all_visibility false'
    );
end;
$$ language plpgsql;

create or replace function test_select_prescription_diff_doc_all_vis_false_notok()
returns setof text as $$
begin
                                          -- other doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1e4a9-6f44-79fc-9a20-3203401ef87e', true);

    return next is(
        (select count(*) from patient_prescriptions
         where prescription_id = 3),  -- seed prescription of patient 4, Test Clinic 2
        0::bigint,
        'Successfully hid the prescription from a different doc of the same clinic , clinic all_visibility false'
    );
end;
$$ language plpgsql;

create or replace function test_insert_prescription_diff_doc_all_vis_false_notok()
returns setof text as $$
begin
                                          -- other doctor of Test Clinic 2
    perform set_config('myapp.user_id', '01a1e4a9-6f44-79fc-9a20-3203401ef87e', true);

    return next throws_ok(
        $q$ insert into patient_prescriptions (
                appointment_id, patient_id, doctor_id, doctor_role, clinic_id, added_by,
                medication, potency, frequency, end_date)
            values (
                35,
                '01a1ec57-1261-7177-8481-4187d1ffb97a'::uuid,  -- patient 4
                '01a1bb72-d005-7939-9cbf-98bf8f28481f'::uuid,  -- first doctor of Test Clinic 2, owns appointment 35
                'Doctor'::e_staff_role,
                '01a1bb6e-5a01-7880-82b7-0bc2ef4583fc'::uuid,  -- Test Clinic 2
                '01a1e4a9-6f44-79fc-9a20-3203401ef87e'::uuid,  -- added_by: other doctor, logged in
                'other doc medication', '500mg', '2 times a day',
                current_date + 7);
        $q$,
        '42501',
        'new row violates row-level security policy for table "patient_prescriptions"',
        'Successfully rejected a different doc of the same clinic inserting a prescription, clinic all_visibility false'
    );
end;
$$ language plpgsql;