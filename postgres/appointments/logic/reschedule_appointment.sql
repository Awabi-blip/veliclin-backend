-- Active: 1786733926332@@127.0.0.1@5433@veliclin_database
select * from appointments join clinics on appointments.clinic_id = clinics.clinic_id;

set myapp.user_id = '01a07759-3b0e-7c2a-980d-fe8ee75586d3'

call reschedule_appointment(26,
'2026-11-23 5:00:00+00'::timestamptz, 
0.5::DECIMAL(2,1),
NULL)

delete from appointments;

select * from doctors_schedule where doctor_id = '01a07759-3b0e-7c2a-980d-fe8ee75586d3';

create or replace procedure reschedule_appointment(
    p_appointment_id bigint,
    p_scheduled_at   timestamptz,
    p_duration_hours decimal(2, 1),
    p_meeting_link   text default null
)
security definer
as $$
declare
    v_staff_id               uuid           := current_setting('myapp.user_id')::uuid;
    v_valid_clinic_id        uuid           := (
        select clinic_id
        from   staffs_in_clinics
        where  staff_id   = v_staff_id
        and    staff_role in (
              'Doctor'::e_staff_role,
              'Manager'::e_staff_role,
              'Receptionist'::e_staff_role
          )
        and is_active = true

    );

    v_timezone                varchar(64);


    v_schedule_id            bigint;
    v_doctor_id              uuid;

    v_patient_id             uuid;
    v_ends_at                timestamptz    := p_scheduled_at + (p_duration_hours * interval '1 hour');
    
    v_appointment_start_day  e_working_days;

    v_appointment_start_time time;
    v_appointment_end_time   time;
begin

    if v_valid_clinic_id is null then
        raise exception using 
        errcode = 'P2001',
        message = 'unauthorised';
    end if; -- BUG: missing end if

    --schema enforces, that doctor_id and clinic_id in appointments
    --exist in the staffs_in_clinics table
    --then when the condition clinic_id = v_valid_clinic_id
    --its to check that clinic_id comes together with the current 
    --staff's clinic_id which is v_valid_clinic_id

    select doctor_id, patient_id
    into   v_doctor_id, v_patient_id
    from   appointments
    where  appointment_id = p_appointment_id
      and  clinic_id      = v_valid_clinic_id;

    if not found then
        raise exception using 
        errcode = 'P2001',
        message = 'appointment either does not exist, or if it does, it is not for the doctor you are trying to update it for';
    end if;

    select timezone into v_timezone from clinics where clinic_id = v_valid_clinic_id;

    if p_duration_hours not in (0.5, 1, 1.5, 2) then
        raise exception using 
        errcode = 'P2001',
        message = 'invalid duration: must be 0.5, 1, 1.5, or 2 hours';
    end if;

    -- perform pg_advisory_xact_lock(
    --     hashtext(v_doctor_id::text),
    --     hashtext(v_patient_id::text)
    -- ); one doctor can only have one appointment with a doctor so unique index catches this.

    select day into v_appointment_start_day
    from lookup_days
    where id = extract(isodow from p_scheduled_at at time zone v_timezone);

    v_appointment_start_time            := (p_scheduled_at at time zone v_timezone)::time;
   
    v_appointment_end_time              := ((p_scheduled_at at time zone v_timezone) + (p_duration_hours * interval '1 hour'))::time;
    
    select schedule_id 
    into   v_schedule_id
    from   doctors_schedule
    where  doctor_id = v_doctor_id
        and  (v_appointment_start_day = day_shift_starts
        or   v_appointment_start_day = day_shift_ends)
        
        and  case
            when time_shift_starts < time_shift_ends then
                v_appointment_start_time >= time_shift_starts
                and v_appointment_end_time <= time_shift_ends

                      
                    --22:00, 10pm      --7:00, 7:00am (9 hours)
            when time_shift_starts > time_shift_ends then
                case                                    
                    when v_appointment_start_time > v_appointment_end_time then
                        v_appointment_start_time >= time_shift_starts
                        and v_appointment_end_time <= time_shift_ends
                            
                            --2:00, 2am                  4:00, 4am       
                    when v_appointment_start_time < v_appointment_end_time then
                        
                            --26:00, or 2am (if we series off 24)           22:00, 10pm                              
                        v_appointment_start_time + INTERVAL '24 hours' >= time_shift_starts
                            --4:00                     7:00am 
                        and v_appointment_end_time <= time_shift_ends      
                end
            end
    for update;

    if not found then
        raise exception using 
        errcode = 'P2001',
        message = 'appointment falls outside the doctor''s available schedule';
    end if;

    update appointments
    set    scheduled_at   = p_scheduled_at,
           ends_at        = v_ends_at,
           meeting_link   = coalesce(p_meeting_link, meeting_link)
    where  appointment_id = p_appointment_id;

    if not found then
        raise exception using 
        errcode = 'P2001',
        message = 'could not update appointment, either it does not exist, or time overlaps';
    end if;

end;
$$ language plpgsql;