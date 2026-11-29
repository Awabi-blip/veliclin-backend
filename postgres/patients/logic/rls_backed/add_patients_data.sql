# auth managed by RLS


create or replace procedure add_patients_data (
    p_patient_id  uuid,
    p_neurotype   e_neurotype,
    p_blood_type  e_blood_type,
    p_height_cm   decimal(4,1),
    p_weight_kg   decimal(5,2),
    p_note        varchar(500)
) as $$
declare
    v_valid_clinic_id uuid;
    v_added_by_id     uuid;
begin
    
    select clinic_id, added_by
    into   v_valid_clinic_id, v_added_by_id
    from   patients_in_clinics
    where  patient_id = p_patient_id;

    if not found
        then raise exception using
        errcode = 'P2001',
        message = 'the patient does not exist';
    end if;

    insert into patients_information(
        patient_id, added_by, clinic_id, neurotype, blood_type,
        height_cm, weight_kg, note
    ) values (
        p_patient_id, v_added_by_id, v_valid_clinic_id,
        p_neurotype, p_blood_type, p_height_cm, p_weight_kg,
        p_note)
    on conflict (patient_id)
    do update set 
        neurotype  = excluded.neurotype,
        blood_type = excluded.blood_type,
        height_cm  = excluded.height_cm,
        weight_kg  = excluded.weight_kg,
        note       = excluded.note;

end
$$ language plpgsql;
    

select * from patients_in_clinics;

create or replace function test_proc_insert_patient_information_same_doc_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next lives_ok(
        $q$ call add_patients_data(
                '01a08549-7804-7e9b-879a-5d46e1226b8f'::UUID, -- patient 3, no patient information
                'ASD'::e_neurotype,
                'A+'::e_blood_type,
                181.1,
                100.00,
                'first note');
        $q$,
        'Insert through the procedure ran without error as the doctor of the same clinic'
    );

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08549-7804-7e9b-879a-5d46e1226b8f'::uuid),
        1::bigint,
        'Successfully created one patient information row through the procedure'
    );

    return next is(
        (select note from patients_information
         where patient_id = '01a08549-7804-7e9b-879a-5d46e1226b8f'::uuid),
        'first note',
        'Successfully stored the note through the procedure'
    );
end;
$$ language plpgsql;

create or replace function test_proc_update_patient_information_same_doc_ok()
returns setof text as $$
begin
                                          -- doctor of Test Clinic 1
    perform set_config('myapp.user_id', '01a07759-3b0e-7c2a-980d-fe8ee75586d3', true);

    return next lives_ok(
        $q$ call add_patients_data(
                '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::UUID, -- patient 1, already has patient information
                'ASD'::e_neurotype,
                'A+'::e_blood_type,
                175.5,
                90.00,
                'updated via proc');
        $q$,
        'Update through the procedure ran without error as the doctor of the same clinic'
    );

    return next is(
        (select note from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        'updated via proc',
        'Successfully updated the note through the procedure'
    );

    return next is(
        (select weight_kg from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        90.00::decimal(5,2),
        'Successfully updated the weight through the procedure'
    );

    return next is(
        (select count(*) from patients_information
         where patient_id = '01a08544-4d19-7473-8d0c-d9c7d32ee9e0'::uuid),
        1::bigint,
        'Still exactly one patient information row after the update'
    );
end;
$$ language plpgsql;