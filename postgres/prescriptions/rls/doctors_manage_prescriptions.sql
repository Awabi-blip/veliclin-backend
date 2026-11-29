-- Active: 1786733926332@@127.0.0.1@5433@veliclin_database

alter table patient_prescriptions enable row level security;

set role postgres;

create policy doctors_manage_prescriptions
on            patient_prescriptions
for all
using (
    doctor_id  = NULLIF(current_setting('myapp.user_id', true), '')::uuid

);

