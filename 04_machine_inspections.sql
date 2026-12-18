-- ============================================================================
-- HOSPITAL WATER MANAGEMENT SYSTEM
-- File: supabase/04_machine_inspections.sql
-- Description: Adds Machine Inspection module (ระบบตรวจเช็คเครื่องจักรประจำวัน)
--              covering Morning / Afternoon / Night shifts, RLS, Audit Triggers,
--              Grants, and updated get_database_stats() RPC.
-- ============================================================================
-- Run this ONCE in Supabase SQL Editor.
-- ============================================================================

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

-- Actor stamp & automatic Audit Log triggers
DROP TRIGGER IF EXISTS trg_stamp_machine_inspections ON public.machine_inspections;
CREATE TRIGGER trg_stamp_machine_inspections
    BEFORE INSERT OR UPDATE ON public.machine_inspections
    FOR EACH ROW EXECUTE FUNCTION public.stamp_operational_actor();

DROP TRIGGER IF EXISTS trg_audit_machine_inspections ON public.machine_inspections;
CREATE TRIGGER trg_audit_machine_inspections
    AFTER INSERT OR UPDATE OR DELETE ON public.machine_inspections
    FOR EACH ROW EXECUTE FUNCTION public.log_table_audit();

-- Row Level Security (RLS)
ALTER TABLE public.machine_inspections ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Approved users select machine_inspections" ON public.machine_inspections;
CREATE POLICY "Approved users select machine_inspections"
    ON public.machine_inspections FOR SELECT
    TO authenticated
    USING (
        public.is_approved_user()
        AND (deleted_at IS NULL OR public.has_role(ARRAY['super_admin', 'admin']))
    );

DROP POLICY IF EXISTS "Staff and above insert machine_inspections" ON public.machine_inspections;
CREATE POLICY "Staff and above insert machine_inspections"
    ON public.machine_inspections FOR INSERT
    TO authenticated
    WITH CHECK (
        public.has_role(ARRAY['super_admin', 'admin', 'staff'])
        AND deleted_at IS NULL
    );

DROP POLICY IF EXISTS "Authorized update machine_inspections" ON public.machine_inspections;
CREATE POLICY "Authorized update machine_inspections"
    ON public.machine_inspections FOR UPDATE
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

DROP POLICY IF EXISTS "Super Admin hard delete machine_inspections" ON public.machine_inspections;
CREATE POLICY "Super Admin hard delete machine_inspections"
    ON public.machine_inspections FOR DELETE
    TO authenticated
    USING (public.is_super_admin());

-- Explicit grants for authenticated role (Postgres 15+/17)
GRANT SELECT, INSERT, UPDATE, DELETE ON public.machine_inspections TO authenticated;

-- Update get_database_stats() to include machine_inspections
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

GRANT EXECUTE ON FUNCTION public.get_database_stats() TO authenticated;

-- Verify table creation
SELECT 'machine_inspections ready' AS status, count(*) AS current_rows FROM public.machine_inspections;
