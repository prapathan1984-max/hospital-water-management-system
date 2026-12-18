-- ============================================================================
-- HOSPITAL WATER MANAGEMENT SYSTEM
-- File: supabase/01_schema_and_rls.sql
-- Description: Full PostgreSQL Schema, Triggers, Audit Logging, Dynamic Schema
--              Extensions, Storage Policies, and Row Level Security (RLS)
-- ============================================================================
-- Run this file ONCE in Supabase SQL Editor (Project -> SQL Editor -> New Query)
-- After running this file, run supabase/02_bootstrap_super_admin.sql to assign
-- the single Super Admin account (Username: Sangtawan).
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ----------------------------------------------------------------------------
-- 1. ENUM / DOMAIN TYPES & CORE TABLES
-- ----------------------------------------------------------------------------

-- 1.1 User Profiles (linked 1:1 with auth.users; NEVER stores plaintext passwords)
CREATE TABLE IF NOT EXISTS public.user_profiles (
    id              UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    full_name       TEXT NOT NULL CHECK (char_length(trim(full_name)) >= 2),
    username        TEXT NOT NULL CHECK (username ~ '^[A-Za-z0-9._-]{3,32}$'),
    email           TEXT NOT NULL CHECK (position('@' in email) > 1),
    department      TEXT NOT NULL DEFAULT 'งานบริหารจัดการน้ำประปา',
    phone           TEXT,
    role            TEXT NOT NULL DEFAULT 'viewer'
                        CHECK (role IN ('super_admin', 'admin', 'staff', 'viewer')),
    status          TEXT NOT NULL DEFAULT 'pending'
                        CHECK (status IN ('pending', 'approved', 'rejected', 'suspended')),
    approved_by     UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    approved_at     TIMESTAMPTZ,
    rejection_reason TEXT,
    last_login_at   TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- Strict rule: Only username 'Sangtawan' (case-insensitive) may hold super_admin role
    CONSTRAINT chk_super_admin_username
        CHECK (role <> 'super_admin' OR lower(username) = 'sangtawan')
);

-- Unique case-insensitive username & email
CREATE UNIQUE INDEX IF NOT EXISTS idx_user_profiles_username_lower
    ON public.user_profiles (lower(username));
CREATE UNIQUE INDEX IF NOT EXISTS idx_user_profiles_email_lower
    ON public.user_profiles (lower(email));
-- Strict rule: Maximum 1 Super Admin account in the entire database
CREATE UNIQUE INDEX IF NOT EXISTS idx_user_profiles_single_super_admin
    ON public.user_profiles ((true))
    WHERE role = 'super_admin';

-- 1.2 System Settings (singleton row id = 1)
CREATE TABLE IF NOT EXISTS public.system_settings (
    id                      INTEGER PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    hospital_name           TEXT NOT NULL DEFAULT 'โรงพยาบาล (ตั้งค่าชื่อโรงพยาบาล)',
    department_name         TEXT NOT NULL DEFAULT 'งานบริหารจัดการน้ำประปาและสิ่งแวดล้อม',
    hospital_logo_url       TEXT,
    site_redirect_url       TEXT,
    cl_min_mgl              NUMERIC(6,3) NOT NULL DEFAULT 0.200,
    cl_max_mgl              NUMERIC(6,3) NOT NULL DEFAULT 0.500,
    cl_tank_min_mgl         NUMERIC(6,3) NOT NULL DEFAULT 0.500,
    cl_tank_max_mgl         NUMERIC(6,3) NOT NULL DEFAULT 1.000,
    ph_min                  NUMERIC(4,2) NOT NULL DEFAULT 6.50,
    ph_max                  NUMERIC(4,2) NOT NULL DEFAULT 8.50,
    turbidity_max_ntu       NUMERIC(6,2) NOT NULL DEFAULT 4.00,
    water_unit_rate         NUMERIC(10,2) NOT NULL DEFAULT 15.00,
    electric_unit_rate      NUMERIC(10,2) NOT NULL DEFAULT 4.50,
    updated_by              UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO public.system_settings (id)
VALUES (1)
ON CONFLICT (id) DO NOTHING;

-- 1.3 Water Meter Readings (ระบบมิเตอร์น้ำ)
CREATE TABLE IF NOT EXISTS public.water_meters (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    recorded_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
    meter_code          TEXT NOT NULL,
    meter_location      TEXT NOT NULL,
    previous_reading    NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (previous_reading >= 0),
    current_reading     NUMERIC(14,2) NOT NULL CHECK (current_reading >= 0),
    usage_m3            NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (usage_m3 >= 0),
    water_pressure_bar  NUMERIC(6,2),
    meter_condition     TEXT NOT NULL DEFAULT 'ปกติ'
                            CHECK (meter_condition IN ('ปกติ', 'ชำรุด', 'รั่วซึม', 'เปลี่ยนมิเตอร์')),
    photo_url           TEXT,
    notes               TEXT,
    extra_fields        JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_by          UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id),
    created_by_name     TEXT NOT NULL DEFAULT '',
    updated_by          UUID REFERENCES auth.users(id),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at          TIMESTAMPTZ,
    deleted_by          UUID REFERENCES auth.users(id)
);

CREATE INDEX IF NOT EXISTS idx_water_meters_recorded_at ON public.water_meters (recorded_at DESC);
CREATE INDEX IF NOT EXISTS idx_water_meters_meter_code ON public.water_meters (meter_code);
CREATE INDEX IF NOT EXISTS idx_water_meters_deleted_at ON public.water_meters (deleted_at);

-- 1.4 Electric Meter Readings (ระบบมิเตอร์ไฟฟ้า)
CREATE TABLE IF NOT EXISTS public.electric_meters (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    recorded_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
    meter_code          TEXT NOT NULL,
    meter_location      TEXT NOT NULL,
    previous_reading    NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (previous_reading >= 0),
    current_reading     NUMERIC(14,2) NOT NULL CHECK (current_reading >= 0),
    usage_kwh           NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (usage_kwh >= 0),
    unit_rate           NUMERIC(10,2) NOT NULL DEFAULT 4.50 CHECK (unit_rate >= 0),
    estimated_cost      NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (estimated_cost >= 0),
    voltage_v           NUMERIC(8,2),
    current_a           NUMERIC(8,2),
    equipment_status    TEXT NOT NULL DEFAULT 'ปกติ'
                            CHECK (equipment_status IN ('ปกติ', 'ผิดปกติ', 'ซ่อมบำรุง')),
    photo_url           TEXT,
    notes               TEXT,
    extra_fields        JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_by          UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id),
    created_by_name     TEXT NOT NULL DEFAULT '',
    updated_by          UUID REFERENCES auth.users(id),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at          TIMESTAMPTZ,
    deleted_by          UUID REFERENCES auth.users(id)
);

CREATE INDEX IF NOT EXISTS idx_electric_meters_recorded_at ON public.electric_meters (recorded_at DESC);
CREATE INDEX IF NOT EXISTS idx_electric_meters_meter_code ON public.electric_meters (meter_code);
CREATE INDEX IF NOT EXISTS idx_electric_meters_deleted_at ON public.electric_meters (deleted_at);

-- 1.5 Chlorine Mixing Records (ระบบผสมคลอรีน)
CREATE TABLE IF NOT EXISTS public.chlorine_mixing (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    recorded_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
    tank_name               TEXT NOT NULL,
    chlorine_type           TEXT NOT NULL,
    chemical_strength_pct   NUMERIC(6,2) NOT NULL DEFAULT 65.00 CHECK (chemical_strength_pct > 0 AND chemical_strength_pct <= 100),
    chlorine_amount         NUMERIC(10,3) NOT NULL CHECK (chlorine_amount > 0),
    chlorine_unit           TEXT NOT NULL DEFAULT 'กก.' CHECK (chlorine_unit IN ('กก.', 'กรัม', 'ลิตร')),
    water_volume_liters     NUMERIC(12,2) NOT NULL CHECK (water_volume_liters > 0),
    concentration_pct       NUMERIC(8,4),
    batch_no                TEXT,
    photo_url               TEXT,
    notes                   TEXT,
    extra_fields            JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_by              UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id),
    created_by_name         TEXT NOT NULL DEFAULT '',
    updated_by              UUID REFERENCES auth.users(id),
    created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at              TIMESTAMPTZ,
    deleted_by              UUID REFERENCES auth.users(id)
);

CREATE INDEX IF NOT EXISTS idx_chlorine_mixing_recorded_at ON public.chlorine_mixing (recorded_at DESC);
CREATE INDEX IF NOT EXISTS idx_chlorine_mixing_deleted_at ON public.chlorine_mixing (deleted_at);

-- 1.6 Chlorine Dosing Records (ระบบเติมคลอรีน)
CREATE TABLE IF NOT EXISTS public.chlorine_dosing (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    recorded_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
    dosing_point            TEXT NOT NULL,
    dosing_rate_lph         NUMERIC(8,2) CHECK (dosing_rate_lph >= 0),
    tank_level_before_l     NUMERIC(10,2) CHECK (tank_level_before_l >= 0),
    tank_level_after_l      NUMERIC(10,2) CHECK (tank_level_after_l >= 0),
    dosing_volume_l         NUMERIC(10,2) NOT NULL CHECK (dosing_volume_l >= 0),
    stroke_pct              NUMERIC(5,2) CHECK (stroke_pct >= 0 AND stroke_pct <= 100),
    outlet_residual_cl      NUMERIC(6,3) CHECK (outlet_residual_cl >= 0),
    pump_status             TEXT NOT NULL DEFAULT 'ทำงานปกติ'
                                CHECK (pump_status IN ('ทำงานปกติ', 'ต้องปรับตั้ง', 'ขัดข้อง', 'หยุดซ่อมบำรุง')),
    photo_url               TEXT,
    notes                   TEXT,
    extra_fields            JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_by              UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id),
    created_by_name         TEXT NOT NULL DEFAULT '',
    updated_by              UUID REFERENCES auth.users(id),
    created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at              TIMESTAMPTZ,
    deleted_by              UUID REFERENCES auth.users(id)
);

CREATE INDEX IF NOT EXISTS idx_chlorine_dosing_recorded_at ON public.chlorine_dosing (recorded_at DESC);
CREATE INDEX IF NOT EXISTS idx_chlorine_dosing_deleted_at ON public.chlorine_dosing (deleted_at);

-- 1.7 Water Quality Inspection Records (ระบบตรวจสอบคุณภาพน้ำ)
CREATE TABLE IF NOT EXISTS public.water_quality (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    recorded_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
    shift                   TEXT NOT NULL DEFAULT 'เช้า'
                                CHECK (shift IN ('เช้า', 'บ่าย', 'ดึก', 'พิเศษ')),
    sampling_point          TEXT NOT NULL,
    point_type              TEXT NOT NULL DEFAULT 'ปลายทาง'
                                CHECK (point_type IN ('ต้นทาง', 'กลางทาง', 'ปลายทาง')),
    residual_chlorine_mgl   NUMERIC(6,3) NOT NULL CHECK (residual_chlorine_mgl >= 0),
    ph_value                NUMERIC(4,2) NOT NULL CHECK (ph_value >= 0 AND ph_value <= 14),
    turbidity_ntu           NUMERIC(8,2) CHECK (turbidity_ntu >= 0),
    temperature_c           NUMERIC(5,2),
    tds_ppm                 NUMERIC(10,2),
    color_odor_status       TEXT NOT NULL DEFAULT 'ปกติ'
                                CHECK (color_odor_status IN ('ปกติ', 'มีกลิ่นคลอรีนแรง', 'ขุ่น', 'มีสี/ตะกอน')),
    overall_status          TEXT NOT NULL DEFAULT 'pass'
                                CHECK (overall_status IN ('pass', 'warning', 'fail')),
    corrective_action       TEXT,
    photo_url               TEXT,
    notes                   TEXT,
    extra_fields            JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_by              UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id),
    created_by_name         TEXT NOT NULL DEFAULT '',
    updated_by              UUID REFERENCES auth.users(id),
    created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at              TIMESTAMPTZ,
    deleted_by              UUID REFERENCES auth.users(id)
);

CREATE INDEX IF NOT EXISTS idx_water_quality_recorded_at ON public.water_quality (recorded_at DESC);
CREATE INDEX IF NOT EXISTS idx_water_quality_status ON public.water_quality (overall_status);
CREATE INDEX IF NOT EXISTS idx_water_quality_deleted_at ON public.water_quality (deleted_at);

-- 1.8 Machine Inspection Records (ระบบตรวจเช็คเครื่องจักร)
CREATE TABLE IF NOT EXISTS public.machine_inspections (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    recorded_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
    shift               TEXT NOT NULL DEFAULT 'เช้า'
                            CHECK (shift IN ('เช้า', 'บ่าย', 'ดึก', 'พิเศษ')),
    machine_code        TEXT NOT NULL,
    machine_name        TEXT NOT NULL,
    operating_hours     NUMERIC(12,2) CHECK (operating_hours >= 0),
    pressure_bar        NUMERIC(6,2) CHECK (pressure_bar >= 0),
    motor_current_a     NUMERIC(8,2) CHECK (motor_current_a >= 0),
    temperature_c       NUMERIC(6,2),
    vibration_noise     TEXT NOT NULL DEFAULT 'ปกติ'
                            CHECK (vibration_noise IN ('ปกติ', 'สั่นผิดปกติ', 'มีเสียงดังผิดปกติ')),
    leakage_status      TEXT NOT NULL DEFAULT 'ไม่รั่วซึม'
                            CHECK (leakage_status IN ('ไม่รั่วซึม', 'ซึมเล็กน้อย', 'รั่วซึมต้องซ่อม')),
    machine_status      TEXT NOT NULL DEFAULT 'ทำงานปกติ'
                            CHECK (machine_status IN ('ทำงานปกติ', 'เฝ้าระวัง', 'ผิดปกติ', 'หยุดซ่อมบำรุง')),
    corrective_action   TEXT,
    photo_url           TEXT,
    notes               TEXT,
    extra_fields        JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_by          UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id),
    created_by_name     TEXT NOT NULL DEFAULT '',
    updated_by          UUID REFERENCES auth.users(id),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at          TIMESTAMPTZ,
    deleted_by          UUID REFERENCES auth.users(id)
);

CREATE INDEX IF NOT EXISTS idx_machine_inspections_recorded_at ON public.machine_inspections (recorded_at DESC);
CREATE INDEX IF NOT EXISTS idx_machine_inspections_code ON public.machine_inspections (machine_code);
CREATE INDEX IF NOT EXISTS idx_machine_inspections_status ON public.machine_inspections (machine_status);
CREATE INDEX IF NOT EXISTS idx_machine_inspections_deleted_at ON public.machine_inspections (deleted_at);

-- ----------------------------------------------------------------------------
-- 2. EXTENSIBILITY TABLES (Super Admin: Custom Menus, Custom Tables, Custom Fields)
-- ----------------------------------------------------------------------------

-- 2.1 Custom Fields on Core or Custom Tables
CREATE TABLE IF NOT EXISTS public.custom_fields (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    target_module   TEXT NOT NULL,
    field_key       TEXT NOT NULL CHECK (field_key ~ '^[a-z][a-z0-9_]{1,40}$'),
    field_label     TEXT NOT NULL,
    field_type      TEXT NOT NULL DEFAULT 'text'
                        CHECK (field_type IN ('text', 'number', 'date', 'select', 'textarea')),
    field_options   JSONB NOT NULL DEFAULT '[]'::jsonb,
    is_required     BOOLEAN NOT NULL DEFAULT false,
    sort_order      INTEGER NOT NULL DEFAULT 0,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    created_by      UUID REFERENCES auth.users(id),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (target_module, field_key)
);

-- 2.2 Custom Tables (Dynamic Modules created by Super Admin)
CREATE TABLE IF NOT EXISTS public.custom_tables (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    table_slug      TEXT NOT NULL UNIQUE CHECK (table_slug ~ '^[a-z][a-z0-9_]{1,40}$'),
    display_name    TEXT NOT NULL,
    description     TEXT,
    icon_name       TEXT NOT NULL DEFAULT 'table',
    accent_color    TEXT NOT NULL DEFAULT '#168BDF',
    schema_columns  JSONB NOT NULL DEFAULT '[]'::jsonb,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    created_by      UUID REFERENCES auth.users(id),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2.3 Custom Menus (Dynamic Sidebar Links created by Super Admin)
CREATE TABLE IF NOT EXISTS public.custom_menus (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    menu_label          TEXT NOT NULL,
    menu_slug           TEXT NOT NULL UNIQUE CHECK (menu_slug ~ '^[a-z][a-z0-9_-]{1,40}$'),
    icon_name           TEXT NOT NULL DEFAULT 'layers',
    target_type         TEXT NOT NULL DEFAULT 'custom_table'
                            CHECK (target_type IN ('custom_table', 'external_url', 'info_page')),
    custom_table_id     UUID REFERENCES public.custom_tables(id) ON DELETE CASCADE,
    external_url        TEXT,
    info_content        TEXT,
    min_role            TEXT NOT NULL DEFAULT 'viewer'
                            CHECK (min_role IN ('viewer', 'staff', 'admin', 'super_admin')),
    sort_order          INTEGER NOT NULL DEFAULT 100,
    is_active           BOOLEAN NOT NULL DEFAULT true,
    created_by          UUID REFERENCES auth.users(id),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2.4 Custom Records (Data rows belonging to custom_tables)
CREATE TABLE IF NOT EXISTS public.custom_records (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    custom_table_id     UUID NOT NULL REFERENCES public.custom_tables(id) ON DELETE CASCADE,
    recorded_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
    data                JSONB NOT NULL DEFAULT '{}'::jsonb,
    photo_url           TEXT,
    notes               TEXT,
    created_by          UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id),
    created_by_name     TEXT NOT NULL DEFAULT '',
    updated_by          UUID REFERENCES auth.users(id),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at          TIMESTAMPTZ,
    deleted_by          UUID REFERENCES auth.users(id)
);

CREATE INDEX IF NOT EXISTS idx_custom_records_table ON public.custom_records (custom_table_id, recorded_at DESC);
CREATE INDEX IF NOT EXISTS idx_custom_records_deleted ON public.custom_records (deleted_at);

-- ----------------------------------------------------------------------------
-- 3. AUDIT LOGS & BACKUP LOGS
-- ----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.audit_logs (
    id              BIGSERIAL PRIMARY KEY,
    actor_id        UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    actor_username  TEXT,
    actor_name      TEXT,
    actor_role      TEXT,
    action          TEXT NOT NULL,
    table_name      TEXT NOT NULL,
    record_id       TEXT,
    old_data        JSONB,
    new_data        JSONB,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON public.audit_logs (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_logs_table_name ON public.audit_logs (table_name);
CREATE INDEX IF NOT EXISTS idx_audit_logs_actor_id ON public.audit_logs (actor_id);

CREATE TABLE IF NOT EXISTS public.backup_logs (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    backup_type     TEXT NOT NULL DEFAULT 'full_json',
    file_name       TEXT NOT NULL,
    total_records   INTEGER NOT NULL DEFAULT 0,
    summary         JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_by      UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_by_name TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- 4. SECURITY DEFINER HELPER FUNCTIONS (SERVER-SIDE RBAC — NEVER JS-ONLY)
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.get_my_role()
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT role
    FROM public.user_profiles
    WHERE id = auth.uid()
      AND status = 'approved'
    LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.is_approved_user()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.user_profiles
        WHERE id = auth.uid()
          AND status = 'approved'
    );
$$;

CREATE OR REPLACE FUNCTION public.has_role(allowed_roles TEXT[])
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.user_profiles
        WHERE id = auth.uid()
          AND status = 'approved'
          AND role = ANY(allowed_roles)
    );
$$;

CREATE OR REPLACE FUNCTION public.is_super_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.user_profiles
        WHERE id = auth.uid()
          AND status = 'approved'
          AND role = 'super_admin'
          AND lower(username) = 'sangtawan'
    );
$$;

-- Safe RPC: Resolve Username OR Email -> Email for Login without exposing user_profiles publicly
CREATE OR REPLACE FUNCTION public.resolve_login_email(p_identifier TEXT)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_clean TEXT := trim(COALESCE(p_identifier, ''));
    v_email TEXT;
BEGIN
    IF v_clean = '' THEN
        RETURN NULL;
    END IF;

    IF position('@' in v_clean) > 0 THEN
        RETURN lower(v_clean);
    END IF;

    SELECT lower(email)
    INTO v_email
    FROM public.user_profiles
    WHERE lower(username) = lower(v_clean)
    LIMIT 1;

    RETURN v_email;
END;
$$;

-- Safe RPC: Check Username & Email Availability prior to Registration
CREATE OR REPLACE FUNCTION public.check_registration_availability(
    p_username TEXT,
    p_email TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_username_taken BOOLEAN;
    v_email_taken BOOLEAN;
BEGIN
    SELECT EXISTS (
        SELECT 1 FROM public.user_profiles
        WHERE lower(username) = lower(trim(COALESCE(p_username, '')))
    ) INTO v_username_taken;

    SELECT EXISTS (
        SELECT 1 FROM public.user_profiles
        WHERE lower(email) = lower(trim(COALESCE(p_email, '')))
    ) INTO v_email_taken;

    RETURN jsonb_build_object(
        'username_taken', v_username_taken,
        'email_taken', v_email_taken
    );
END;
$$;

-- Safe RPC: Update last_login_at for the authenticated user
CREATE OR REPLACE FUNCTION public.record_my_login()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_profile public.user_profiles%ROWTYPE;
BEGIN
    IF auth.uid() IS NULL THEN
        RETURN;
    END IF;

    UPDATE public.user_profiles
    SET last_login_at = now()
    WHERE id = auth.uid()
    RETURNING * INTO v_profile;

    IF FOUND AND v_profile.status = 'approved' THEN
        INSERT INTO public.audit_logs (
            actor_id, actor_username, actor_name, actor_role,
            action, table_name, record_id, new_data
        ) VALUES (
            v_profile.id, v_profile.username, v_profile.full_name, v_profile.role,
            'LOGIN', 'auth.sessions', v_profile.id::text,
            jsonb_build_object('last_login_at', v_profile.last_login_at)
        );
    END IF;
END;
$$;

-- Safe RPC: Database statistics & health check (Super Admin & Admin)
CREATE OR REPLACE FUNCTION public.get_database_stats()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF NOT public.has_role(ARRAY['super_admin', 'admin']) THEN
        RAISE EXCEPTION 'Permission denied: admin or super_admin required';
    END IF;

    RETURN jsonb_build_object(
        'users_total', (SELECT count(*) FROM public.user_profiles),
        'users_pending', (SELECT count(*) FROM public.user_profiles WHERE status = 'pending'),
        'users_approved', (SELECT count(*) FROM public.user_profiles WHERE status = 'approved'),
        'water_meters', (SELECT count(*) FROM public.water_meters WHERE deleted_at IS NULL),
        'electric_meters', (SELECT count(*) FROM public.electric_meters WHERE deleted_at IS NULL),
        'chlorine_mixing', (SELECT count(*) FROM public.chlorine_mixing WHERE deleted_at IS NULL),
        'chlorine_dosing', (SELECT count(*) FROM public.chlorine_dosing WHERE deleted_at IS NULL),
        'water_quality', (SELECT count(*) FROM public.water_quality WHERE deleted_at IS NULL),
        'machine_inspections', (SELECT count(*) FROM public.machine_inspections WHERE deleted_at IS NULL),
        'custom_tables', (SELECT count(*) FROM public.custom_tables WHERE is_active = true),
        'custom_fields', (SELECT count(*) FROM public.custom_fields WHERE is_active = true),
        'custom_menus', (SELECT count(*) FROM public.custom_menus WHERE is_active = true),
        'custom_records', (SELECT count(*) FROM public.custom_records WHERE deleted_at IS NULL),
        'audit_logs', (SELECT count(*) FROM public.audit_logs),
        'backup_logs', (SELECT count(*) FROM public.backup_logs),
        'server_time', now()
    );
END;
$$;

-- Safe RPC: Public DB connectivity ping (returns minimal non-sensitive status + hospital branding)
CREATE OR REPLACE FUNCTION public.get_public_branding()
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT jsonb_build_object(
        'connected', true,
        'hospital_name', COALESCE(hospital_name, 'HOSPITAL WATER MANAGEMENT SYSTEM'),
        'department_name', COALESCE(department_name, 'ระบบบริหารจัดการน้ำประปาในโรงพยาบาล'),
        'hospital_logo_url', hospital_logo_url,
        'site_redirect_url', site_redirect_url,
        'server_time', now()
    )
    FROM public.system_settings
    WHERE id = 1
    LIMIT 1;
$$;

GRANT EXECUTE ON FUNCTION public.resolve_login_email(TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_registration_availability(TEXT, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_branding() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_my_login() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_database_stats() TO authenticated;

-- ----------------------------------------------------------------------------
-- 5. TRIGGERS: AUTO-PROFILE ON SIGNUP, RBAC PROTECTION, & AUDIT LOGGING
-- ----------------------------------------------------------------------------

-- 5.1 Automatically create user_profiles on auth.users signup.
-- SECURITY: Always forces role = 'viewer' and status = 'pending'.
-- NEVER trusts client metadata for role or status!
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_full_name  TEXT;
    v_username   TEXT;
    v_department TEXT;
    v_phone      TEXT;
BEGIN
    v_full_name  := COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'full_name'), ''), split_part(NEW.email, '@', 1));
    v_username   := COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'username'), ''), regexp_replace(split_part(NEW.email, '@', 1), '[^A-Za-z0-9._-]', '_', 'g'));
    v_department := COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'department'), ''), 'งานบริหารจัดการน้ำประปา');
    v_phone      := NULLIF(trim(NEW.raw_user_meta_data->>'phone'), '');

    -- Ensure full_name >= 2 chars and username length between 3 and 32 chars
    IF char_length(v_full_name) < 2 THEN
        v_full_name := v_full_name || ' User';
    END IF;
    v_username := left(v_username, 32);
    IF char_length(v_username) < 3 THEN
        v_username := v_username || '_' || substr(replace(NEW.id::text, '-', ''), 1, 4);
    END IF;

    INSERT INTO public.user_profiles (
        id, full_name, username, email, department, phone, role, status
    ) VALUES (
        NEW.id,
        v_full_name,
        v_username,
        lower(NEW.email),
        v_department,
        v_phone,
        'viewer',   -- HARDCODED: cannot self-register as admin or super_admin
        'pending'   -- HARDCODED: requires Admin/Super Admin approval
    );

    INSERT INTO public.audit_logs (
        actor_id, actor_username, actor_name, actor_role,
        action, table_name, record_id, new_data
    ) VALUES (
        NEW.id, v_username, v_full_name, 'viewer',
        'REGISTER', 'user_profiles', NEW.id::text,
        jsonb_build_object('username', v_username, 'email', lower(NEW.email), 'department', v_department, 'status', 'pending')
    );

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_new_auth_user();

-- 5.2 Strict Guard Trigger on user_profiles (Blocks privilege escalation at DB layer!)
CREATE OR REPLACE FUNCTION public.guard_user_profile_changes()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_actor_role TEXT;
    v_jwt_role   TEXT := COALESCE(current_setting('request.jwt.claim.role', true), '');
BEGIN
    NEW.updated_at := now();

    -- Allow trusted SQL Editor / service_role bootstrap operations only (no end-user JWT)
    IF auth.uid() IS NULL AND v_jwt_role NOT IN ('authenticated', 'anon') THEN
        IF NEW.role = 'super_admin' AND lower(NEW.username) <> 'sangtawan' THEN
            RAISE EXCEPTION 'Super Admin username must be Sangtawan';
        END IF;
        RETURN NEW;
    END IF;

    v_actor_role := public.get_my_role();

    -- 1. Nobody via client API can EVER promote anyone (including themselves) to super_admin
    IF NEW.role = 'super_admin' AND OLD.role IS DISTINCT FROM 'super_admin' THEN
        RAISE EXCEPTION 'Forbidden: Cannot assign super_admin role through client API';
    END IF;

    -- 2. Super Admin account cannot be altered/demoted/suspended by non-super-admin
    IF OLD.role = 'super_admin' AND v_actor_role IS DISTINCT FROM 'super_admin' THEN
        RAISE EXCEPTION 'Forbidden: Cannot modify the Super Admin account';
    END IF;

    -- 3. Super Admin cannot accidentally demote or suspend themselves (prevents lockout)
    IF OLD.role = 'super_admin' AND (NEW.role <> 'super_admin' OR NEW.status <> 'approved' OR lower(NEW.username) <> 'sangtawan') THEN
        RAISE EXCEPTION 'Forbidden: Super Admin account Sangtawan must remain active and super_admin';
    END IF;

    -- 4. Users editing their own profile cannot change role, status, or username
    IF auth.uid() = OLD.id THEN
        IF NEW.role IS DISTINCT FROM OLD.role OR NEW.status IS DISTINCT FROM OLD.status THEN
            RAISE EXCEPTION 'Forbidden: Users cannot change their own role or approval status';
        END IF;
        IF lower(NEW.username) IS DISTINCT FROM lower(OLD.username) THEN
            RAISE EXCEPTION 'Forbidden: Username cannot be changed directly';
        END IF;
        RETURN NEW;
    END IF;

    -- 5. Regular Admin restrictions:
    --    - Cannot promote anyone to admin or super_admin (only Super Admin manages Admins)
    --    - Cannot modify existing Admins or Super Admin
    IF v_actor_role = 'admin' THEN
        IF OLD.role IN ('admin', 'super_admin') THEN
            RAISE EXCEPTION 'Forbidden: Only Super Admin can manage Admin or Super Admin accounts';
        END IF;
        IF NEW.role NOT IN ('staff', 'viewer') THEN
            RAISE EXCEPTION 'Forbidden: Admin can only assign Staff or Viewer roles';
        END IF;
    ELSIF v_actor_role <> 'super_admin' THEN
        RAISE EXCEPTION 'Forbidden: Insufficient privileges to modify another user profile';
    END IF;

    -- Stamp approval metadata when transitioning to approved
    IF NEW.status = 'approved' AND OLD.status IS DISTINCT FROM 'approved' THEN
        NEW.approved_by := auth.uid();
        NEW.approved_at := now();
        NEW.rejection_reason := NULL;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_user_profiles ON public.user_profiles;
CREATE TRIGGER trg_guard_user_profiles
    BEFORE UPDATE ON public.user_profiles
    FOR EACH ROW
    EXECUTE FUNCTION public.guard_user_profile_changes();

-- 5.3 Stamp created_by_name & updated_by automatically on operational tables
CREATE OR REPLACE FUNCTION public.stamp_operational_actor()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_actor_name TEXT;
BEGIN
    SELECT full_name INTO v_actor_name
    FROM public.user_profiles
    WHERE id = auth.uid()
    LIMIT 1;

    IF TG_OP = 'INSERT' THEN
        IF NEW.created_by IS NULL THEN
            NEW.created_by := auth.uid();
        END IF;
        IF COALESCE(NEW.created_by_name, '') = '' THEN
            NEW.created_by_name := COALESCE(v_actor_name, 'System');
        END IF;
        NEW.updated_by := auth.uid();
        NEW.updated_at := now();
    ELSIF TG_OP = 'UPDATE' THEN
        NEW.created_by := OLD.created_by;
        NEW.created_by_name := OLD.created_by_name;
        NEW.created_at := OLD.created_at;
        NEW.updated_by := auth.uid();
        NEW.updated_at := now();
        IF NEW.deleted_at IS NOT NULL AND OLD.deleted_at IS NULL THEN
            NEW.deleted_by := auth.uid();
        ELSIF NEW.deleted_at IS NULL AND OLD.deleted_at IS NOT NULL THEN
            NEW.deleted_by := NULL;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

-- 5.4 Universal Automatic Audit Log Trigger
CREATE OR REPLACE FUNCTION public.log_table_audit()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_actor_id       UUID := auth.uid();
    v_actor_username TEXT;
    v_actor_name     TEXT;
    v_actor_role     TEXT;
    v_action         TEXT := TG_OP;
    v_record_id      TEXT;
    v_old_json       JSONB;
    v_new_json       JSONB;
BEGIN
    IF v_actor_id IS NOT NULL THEN
        SELECT username, full_name, role
        INTO v_actor_username, v_actor_name, v_actor_role
        FROM public.user_profiles
        WHERE id = v_actor_id
        LIMIT 1;
    ELSE
        v_actor_username := current_user;
        v_actor_name := 'System / SQL';
        v_actor_role := 'system';
    END IF;

    IF TG_OP = 'INSERT' THEN
        v_new_json := to_jsonb(NEW);
        v_record_id := COALESCE(v_new_json->>'id', '');
    ELSIF TG_OP = 'UPDATE' THEN
        v_old_json := to_jsonb(OLD);
        v_new_json := to_jsonb(NEW);
        v_record_id := COALESCE(v_new_json->>'id', '');

        -- Classify soft delete / restore / approval / role change
        IF TG_TABLE_NAME = 'user_profiles' THEN
            -- Avoid duplicate audit row when record_my_login() only bumps last_login_at
            IF (v_old_json - 'last_login_at' - 'updated_at') = (v_new_json - 'last_login_at' - 'updated_at') THEN
                RETURN NEW;
            END IF;
            IF v_old_json->>'status' IS DISTINCT FROM v_new_json->>'status' THEN
                v_action := 'USER_STATUS_' || upper(v_new_json->>'status');
            ELSIF v_old_json->>'role' IS DISTINCT FROM v_new_json->>'role' THEN
                v_action := 'USER_ROLE_CHANGE';
            END IF;
        ELSIF (v_old_json ? 'deleted_at') THEN
            IF (v_old_json->>'deleted_at') IS NULL AND (v_new_json->>'deleted_at') IS NOT NULL THEN
                v_action := 'SOFT_DELETE';
            ELSIF (v_old_json->>'deleted_at') IS NOT NULL AND (v_new_json->>'deleted_at') IS NULL THEN
                v_action := 'RESTORE';
            END IF;
        END IF;
    ELSIF TG_OP = 'DELETE' THEN
        v_old_json := to_jsonb(OLD);
        v_record_id := COALESCE(v_old_json->>'id', '');
        v_action := 'HARD_DELETE';
    END IF;

    INSERT INTO public.audit_logs (
        actor_id, actor_username, actor_name, actor_role,
        action, table_name, record_id, old_data, new_data
    ) VALUES (
        v_actor_id, v_actor_username, v_actor_name, v_actor_role,
        v_action, TG_TABLE_NAME, v_record_id, v_old_json, v_new_json
    );

    RETURN COALESCE(NEW, OLD);
END;
$$;

-- Attach operational actor stamp + audit triggers to all operational tables
DO $$
DECLARE
    tbl TEXT;
BEGIN
    FOREACH tbl IN ARRAY ARRAY[
        'water_meters', 'electric_meters', 'chlorine_mixing',
        'chlorine_dosing', 'water_quality', 'machine_inspections', 'custom_records'
    ]
    LOOP
        EXECUTE format('DROP TRIGGER IF EXISTS trg_stamp_%I ON public.%I;', tbl, tbl);
        EXECUTE format(
            'CREATE TRIGGER trg_stamp_%I BEFORE INSERT OR UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.stamp_operational_actor();',
            tbl, tbl
        );
        EXECUTE format('DROP TRIGGER IF EXISTS trg_audit_%I ON public.%I;', tbl, tbl);
        EXECUTE format(
            'CREATE TRIGGER trg_audit_%I AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.log_table_audit();',
            tbl, tbl
        );
    END LOOP;
END;
$$;

-- Attach audit triggers to admin/config tables
DO $$
DECLARE
    tbl TEXT;
BEGIN
    FOREACH tbl IN ARRAY ARRAY[
        'user_profiles', 'system_settings', 'custom_fields',
        'custom_tables', 'custom_menus', 'backup_logs'
    ]
    LOOP
        EXECUTE format('DROP TRIGGER IF EXISTS trg_audit_%I ON public.%I;', tbl, tbl);
        EXECUTE format(
            'CREATE TRIGGER trg_audit_%I AFTER UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.log_table_audit();',
            tbl, tbl
        );
    END LOOP;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_custom_config_insert_fields ON public.custom_fields;
CREATE TRIGGER trg_audit_custom_config_insert_fields
    AFTER INSERT ON public.custom_fields FOR EACH ROW EXECUTE FUNCTION public.log_table_audit();

DROP TRIGGER IF EXISTS trg_audit_custom_config_insert_tables ON public.custom_tables;
CREATE TRIGGER trg_audit_custom_config_insert_tables
    AFTER INSERT ON public.custom_tables FOR EACH ROW EXECUTE FUNCTION public.log_table_audit();

DROP TRIGGER IF EXISTS trg_audit_custom_config_insert_menus ON public.custom_menus;
CREATE TRIGGER trg_audit_custom_config_insert_menus
    AFTER INSERT ON public.custom_menus FOR EACH ROW EXECUTE FUNCTION public.log_table_audit();

DROP TRIGGER IF EXISTS trg_audit_backup_logs_insert ON public.backup_logs;
CREATE TRIGGER trg_audit_backup_logs_insert
    AFTER INSERT ON public.backup_logs FOR EACH ROW EXECUTE FUNCTION public.log_table_audit();

-- ----------------------------------------------------------------------------
-- 6. ROW LEVEL SECURITY (RLS) POLICIES
-- ----------------------------------------------------------------------------

ALTER TABLE public.user_profiles   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.system_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.water_meters    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.electric_meters ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chlorine_mixing ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chlorine_dosing ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.water_quality   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.machine_inspections ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.custom_fields   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.custom_tables   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.custom_menus    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.custom_records  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.backup_logs     ENABLE ROW LEVEL SECURITY;

-- 6.1 user_profiles policies
DROP POLICY IF EXISTS "Users can view own profile" ON public.user_profiles;
CREATE POLICY "Users can view own profile"
    ON public.user_profiles FOR SELECT
    TO authenticated
    USING (id = auth.uid());

DROP POLICY IF EXISTS "Admins and Super Admin can view all profiles" ON public.user_profiles;
CREATE POLICY "Admins and Super Admin can view all profiles"
    ON public.user_profiles FOR SELECT
    TO authenticated
    USING (public.has_role(ARRAY['super_admin', 'admin']));

DROP POLICY IF EXISTS "Users can update own safe profile fields" ON public.user_profiles;
CREATE POLICY "Users can update own safe profile fields"
    ON public.user_profiles FOR UPDATE
    TO authenticated
    USING (id = auth.uid())
    WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS "Admin and Super Admin can manage eligible users" ON public.user_profiles;
CREATE POLICY "Admin and Super Admin can manage eligible users"
    ON public.user_profiles FOR UPDATE
    TO authenticated
    USING (public.has_role(ARRAY['super_admin', 'admin']))
    WITH CHECK (public.has_role(ARRAY['super_admin', 'admin']));

-- 6.2 system_settings policies
DROP POLICY IF EXISTS "Approved users can read settings" ON public.system_settings;
CREATE POLICY "Approved users can read settings"
    ON public.system_settings FOR SELECT
    TO authenticated
    USING (public.is_approved_user());

DROP POLICY IF EXISTS "Only Super Admin can update settings" ON public.system_settings;
CREATE POLICY "Only Super Admin can update settings"
    ON public.system_settings FOR UPDATE
    TO authenticated
    USING (public.is_super_admin())
    WITH CHECK (public.is_super_admin());

-- 6.3 Operational Tables Policies (water_meters, electric_meters, chlorine_mixing, chlorine_dosing, water_quality, custom_records)
DO $$
DECLARE
    tbl TEXT;
BEGIN
    FOREACH tbl IN ARRAY ARRAY[
        'water_meters', 'electric_meters', 'chlorine_mixing',
        'chlorine_dosing', 'water_quality', 'machine_inspections', 'custom_records'
    ]
    LOOP
        -- SELECT: All approved users see active records; Admin & Super Admin also see soft-deleted records (Recycle Bin)
        EXECUTE format('DROP POLICY IF EXISTS "Approved users select %I" ON public.%I;', tbl, tbl);
        EXECUTE format($p$
            CREATE POLICY "Approved users select %I"
                ON public.%I FOR SELECT
                TO authenticated
                USING (
                    public.is_approved_user()
                    AND (deleted_at IS NULL OR public.has_role(ARRAY['super_admin', 'admin']))
                );
        $p$, tbl, tbl);

        -- INSERT: Staff, Admin, Super Admin only
        EXECUTE format('DROP POLICY IF EXISTS "Staff and above insert %I" ON public.%I;', tbl, tbl);
        EXECUTE format($p$
            CREATE POLICY "Staff and above insert %I"
                ON public.%I FOR INSERT
                TO authenticated
                WITH CHECK (
                    public.has_role(ARRAY['super_admin', 'admin', 'staff'])
                    AND deleted_at IS NULL
                );
        $p$, tbl, tbl);

        -- UPDATE: Admin & Super Admin can edit/soft-delete/restore any record;
        --         Staff can edit only their own non-deleted records (and cannot soft-delete)
        EXECUTE format('DROP POLICY IF EXISTS "Authorized update %I" ON public.%I;', tbl, tbl);
        EXECUTE format($p$
            CREATE POLICY "Authorized update %I"
                ON public.%I FOR UPDATE
                TO authenticated
                USING (
                    public.has_role(ARRAY['super_admin', 'admin'])
                    OR (
                        public.has_role(ARRAY['staff'])
                        AND created_by = auth.uid()
                        AND deleted_at IS NULL
                    )
                )
                WITH CHECK (
                    public.has_role(ARRAY['super_admin', 'admin'])
                    OR (
                        public.has_role(ARRAY['staff'])
                        AND created_by = auth.uid()
                        AND deleted_at IS NULL
                    )
                );
        $p$, tbl, tbl);

        -- HARD DELETE: Super Admin only (from Recycle Bin)
        EXECUTE format('DROP POLICY IF EXISTS "Super Admin hard delete %I" ON public.%I;', tbl, tbl);
        EXECUTE format($p$
            CREATE POLICY "Super Admin hard delete %I"
                ON public.%I FOR DELETE
                TO authenticated
                USING (public.is_super_admin());
        $p$, tbl, tbl);
    END LOOP;
END;
$$;

-- 6.4 Extensibility Tables Policies (custom_fields, custom_tables, custom_menus)
DO $$
DECLARE
    tbl TEXT;
BEGIN
    FOREACH tbl IN ARRAY ARRAY['custom_fields', 'custom_tables', 'custom_menus']
    LOOP
        EXECUTE format('DROP POLICY IF EXISTS "Approved users read %I" ON public.%I;', tbl, tbl);
        EXECUTE format($p$
            CREATE POLICY "Approved users read %I"
                ON public.%I FOR SELECT
                TO authenticated
                USING (public.is_approved_user());
        $p$, tbl, tbl);

        EXECUTE format('DROP POLICY IF EXISTS "Super Admin manage %I" ON public.%I;', tbl, tbl);
        EXECUTE format($p$
            CREATE POLICY "Super Admin manage %I"
                ON public.%I FOR ALL
                TO authenticated
                USING (public.is_super_admin())
                WITH CHECK (public.is_super_admin());
        $p$, tbl, tbl);
    END LOOP;
END;
$$;

-- 6.5 audit_logs Policies (Immutable: Read-only for Admin & Super Admin; no client UPDATE/DELETE)
DROP POLICY IF EXISTS "Admin and Super Admin view audit logs" ON public.audit_logs;
CREATE POLICY "Admin and Super Admin view audit logs"
    ON public.audit_logs FOR SELECT
    TO authenticated
    USING (public.has_role(ARRAY['super_admin', 'admin']));

-- 6.6 backup_logs Policies (Super Admin only)
DROP POLICY IF EXISTS "Super Admin manage backup logs" ON public.backup_logs;
CREATE POLICY "Super Admin manage backup logs"
    ON public.backup_logs FOR ALL
    TO authenticated
    USING (public.is_super_admin())
    WITH CHECK (public.is_super_admin());

-- ----------------------------------------------------------------------------
-- 7. SUPABASE STORAGE BUCKET & STORAGE RLS POLICIES
-- ----------------------------------------------------------------------------
-- Creates bucket 'water-attachments' (public read for rendered evidence/logo,
-- authenticated approved staff+ upload, Super Admin / Admin delete).

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'water-attachments',
    'water-attachments',
    true,
    5242880, -- 5 MB max per file
    ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'application/pdf']
)
ON CONFLICT (id) DO UPDATE SET
    public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "Public view water attachments" ON storage.objects;
CREATE POLICY "Public view water attachments"
    ON storage.objects FOR SELECT
    USING (bucket_id = 'water-attachments');

DROP POLICY IF EXISTS "Approved staff upload water attachments" ON storage.objects;
CREATE POLICY "Approved staff upload water attachments"
    ON storage.objects FOR INSERT
    TO authenticated
    WITH CHECK (
        bucket_id = 'water-attachments'
        AND public.has_role(ARRAY['super_admin', 'admin', 'staff'])
    );

DROP POLICY IF EXISTS "Admin and Super Admin delete water attachments" ON storage.objects;
CREATE POLICY "Admin and Super Admin delete water attachments"
    ON storage.objects FOR DELETE
    TO authenticated
    USING (
        bucket_id = 'water-attachments'
        AND public.has_role(ARRAY['super_admin', 'admin'])
    );

-- ----------------------------------------------------------------------------
-- 8. EXPLICIT TABLE & SEQUENCE GRANTS (REQUIRED FOR POSTGRES 15+/17 SUPABASE)
--    Row Level Security (RLS) policies above still strictly control every row!
-- ----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA public TO anon, authenticated;

GRANT SELECT, UPDATE ON public.user_profiles TO authenticated;
GRANT SELECT, UPDATE ON public.system_settings TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON
    public.water_meters,
    public.electric_meters,
    public.chlorine_mixing,
    public.chlorine_dosing,
    public.water_quality,
    public.machine_inspections,
    public.custom_fields,
    public.custom_tables,
    public.custom_menus,
    public.custom_records,
    public.backup_logs
TO authenticated;
-- Audit logs are read-only for clients (written exclusively by SECURITY DEFINER triggers)
GRANT SELECT ON public.audit_logs TO authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;

-- ============================================================================
-- END OF 01_schema_and_rls.sql
-- ============================================================================
