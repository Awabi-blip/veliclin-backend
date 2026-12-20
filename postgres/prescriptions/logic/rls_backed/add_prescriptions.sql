
drop procedure add_prescription;



create or replace procedure add_prescriptions(
    p_appointment_id    bigint,
    p_patient_id        uuid,
    p_medication        text,
    p_potency           text,
    p_frequency         text,
    p_end_date          date,
    p_start_date        date,
    p_metadata          jsonb default null
)
as $$
declare
    v_doctor_id        uuid := current_setting('myapp.user_id');

    v_clinic_id        uuid := (select clinic_id from appointments where appointment_id = p_appointment_id);

begin

    if v_clinic_id is null then
        raise exception using
        errcode = 'P2001',
        message = 'unauthorised';
    end if;

    if p_start_date is null
        then p_start_date = current_date;
    end if;

    insert into patient_prescriptions (
        appointment_id,
        patient_id,
        doctor_id,
        doctor_role,
        clinic_id,
        medication,
        potency,
        frequency,
        start_date,
        end_date,
        metadata
    ) values (
        p_appointment_id,
        p_patient_id,
        v_doctor_id,
        'Doctor'::e_staff_role,
        v_clinic_id,
        p_medication,
        p_potency,
        p_frequency,
        p_start_date,
        p_end_date,
        p_metadata
    );

end;
$$ language plpgsql;