CREATE TYPE e_neurotype AS ENUM ('Typical', 'ASD', 'ADHD', 'OCD', 'Dyslexia',
'Dyspraxia', 'Dyscalculia', 'Dysgraphia');

CREATE TYPE e_blood_type AS ENUM ('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-');

CREATE TABLE IF NOT EXISTS patients_in_clinics ( -- not a junction table
    "patient_id"     UUID NOT NULL DEFAULT gen_v7_uuid(),
    "added_by"       UUID NOT NULL,
    "adder_role"     e_staff_role NOT NULL CHECK ("adder_role" = 'Doctor'::e_staff_role),
    "clinic_id"      UUID NOT NULL,
    "first_name"     VARCHAR(40) NOT NULL,
    "last_name"      VARCHAR(40) NOT NULL,
    "contact_number" VARCHAR(15) NOT NULL CHECK(contact_number ~ '^\+\d{7,15}$'),
    "email"          CITEXT,
    "gender"         e_gender NOT NULL
    UNIQUE ("clinic_id", "contact_number"),
    UNIQUE ("patient_id", "clinic_id", "added_by"),
    UNIQUE ("patient_id", "clinic_id"),
    PRIMARY KEY ("patient_id"),
    FOREIGN KEY ("added_by", "adder_role", "clinic_id") REFERENCES staffs_in_clinics("staff_id", "staff_role","clinic_id")
);

select * from staffs_in_clinics;

INSERT INTO patients_in_clinics 
    (patient_id, added_by, adder_role, clinic_id, first_name, last_name, contact_number, email, gender)
VALUES 
    (gen_v7_uuid(), '019f8cbb-caf8-7fb4-99e4-88421e1167c2', 'Doctor', '019f8cc7-dac4-7568-ae80-c74982b31409', 'Fatima', 'Khan', '+923001234567', 'fatima@example.com', 'Female');

delete from patients_in_clinics;
CREATE TABLE IF NOT EXISTS patients_information (
    "patient_id"  UUID NOT NULL,
    "added_by"    UUID NOT NULL,
    "clinic_id"   UUID NOT NULL,
    "neurotype"   e_neurotype DEFAULT 'Typical'::E_neurotype,
    "blood_type"  e_blood_type,
    "height_cm"   DECIMAL(4,1),
    "weight_kg"   DECIMAL (5,2),
    "note"        VARCHAR(500),
    PRIMARY KEY   ("patient_id"),
    FOREIGN KEY   ("patient_id") REFERENCES patients_in_clinics ("patient_id")
    ON DELETE CASCADE,
    UNIQUE        ("patient_id", "clinic_id"),
    
    FOREIGN KEY   ("patient_id", "added_by", "clinic_id")
    REFERENCES    patients_in_clinics ("patient_id", "added_by", "clinic_id")
    ON DELETE CASCADE
);

set myapp.user_id = '01a0d811-cd16-7437-b1da-8966faec33c4';


ALTER TABLE patients_in_clinics
ADD COLUMN "adder_role" e_staff_role NOT NULL CHECK ("adder_role" = 'Doctor'::e_staff_role),
ADD UNIQUE ("patient_id", "clinic_id", "added_by"),
ADD UNIQUE ("patient_id", "clinic_id"),
ADD FOREIGN KEY ("added_by", "adder_role", "clinic_id") REFERENCES staffs_in_clinics("staff_id", "staff_role", "clinic_id");


ALTER TABLE patients_in_clinics
DROP CONSTRAINT patients_in_clinics_patient_id_clinic_id_key,
ADD CONSTRAINT patients_in_clinics_patient_id_clinic_id_added_by_key
    UNIQUE ("patient_id", "clinic_id", "added_by");
