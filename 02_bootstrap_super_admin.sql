-- ============================================================================
-- HOSPITAL WATER MANAGEMENT SYSTEM
-- File: supabase/02_bootstrap_super_admin.sql
-- Description: Secure One-Time Admin Bootstrap for Super Admin (Username: Sangtawan)
-- ============================================================================
-- SECURITY NOTICE:
--   * NEVER put any password in source code or SQL scripts.
--   * Step 1: Create the Super Admin account in Supabase Auth:
--             - Option A: Register via the website using Username = "Sangtawan"
--             - Option B: Supabase Dashboard -> Authentication -> Users -> Add user
--   * Step 2: Replace the email placeholder below with Sangtawan's real email.
--   * Step 3: Execute this script ONCE in Supabase SQL Editor.
-- ============================================================================

DO $$
DECLARE
    v_target_email TEXT := 'saengtawan5788@gmail.com';
    v_full_name    TEXT := 'ผู้ดูแลระบบสูงสุด (Sangtawan)';
    v_department   TEXT := 'ฝ่ายบริหารระบบน้ำประปาโรงพยาบาล';

    v_user_id      UUID;
    v_existing_sa  INTEGER;
BEGIN
    IF trim(COALESCE(v_target_email, '')) = '' OR position('@' in v_target_email) = 0 THEN
        RAISE EXCEPTION 'กรุณาระบุอีเมลจริงของบัญชี Sangtawan ที่สร้างไว้ใน Supabase Auth ก่อนรันสคริปต์';
    END IF;

    -- Enforce maximum 1 Super Admin account in the entire system
    SELECT count(*) INTO v_existing_sa
    FROM public.user_profiles
    WHERE role = 'super_admin';

    IF v_existing_sa >= 1 THEN
        RAISE EXCEPTION 'ระบบมีบัญชี Super Admin อยู่แล้ว (อนุญาตสูงสุด 1 บัญชีเท่านั้น)';
    END IF;

    -- Locate user in Supabase Auth (auth.users)
    SELECT id INTO v_user_id
    FROM auth.users
    WHERE lower(email) = lower(trim(v_target_email))
    LIMIT 1;

    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'ไม่พบบัญชีอีเมล "%" ใน Supabase Auth กรุณาสร้างบัญชีผ่านหน้าสมัครสมาชิกหรือ Supabase Dashboard -> Authentication -> Users ก่อน', v_target_email;
    END IF;

    -- Ensure Sangtawan username is not occupied by another user
    IF EXISTS (
        SELECT 1 FROM public.user_profiles
        WHERE lower(username) = 'sangtawan' AND id <> v_user_id
    ) THEN
        RAISE EXCEPTION 'Username "Sangtawan" ถูกใช้งานโดยบัญชีอื่นแล้ว กรุณาตรวจสอบตาราง user_profiles';
    END IF;

    -- Promote user to the single Super Admin account (Sangtawan)
    INSERT INTO public.user_profiles (
        id, full_name, username, email, department, role, status, approved_at
    ) VALUES (
        v_user_id,
        v_full_name,
        'Sangtawan',
        lower(trim(v_target_email)),
        v_department,
        'super_admin',
        'approved',
        now()
    )
    ON CONFLICT (id) DO UPDATE SET
        username    = 'Sangtawan',
        role        = 'super_admin',
        status      = 'approved',
        approved_at = now(),
        updated_at  = now();

    -- Record bootstrap event in Audit Logs
    INSERT INTO public.audit_logs (
        actor_id, actor_username, actor_name, actor_role,
        action, table_name, record_id, new_data
    ) VALUES (
        v_user_id, 'Sangtawan', v_full_name, 'super_admin',
        'SUPER_ADMIN_BOOTSTRAP', 'user_profiles', v_user_id::text,
        jsonb_build_object(
            'username', 'Sangtawan',
            'email', lower(trim(v_target_email)),
            'role', 'super_admin',
            'status', 'approved'
        )
    );

    RAISE NOTICE 'สำเร็จ! กำหนดสิทธิ์ Super Admin ให้บัญชี Sangtawan (%) เรียบร้อยแล้ว', lower(trim(v_target_email));
END;
$$;

-- Verify the resulting Super Admin account (should return exactly 1 row)
SELECT id, username, full_name, email, role, status, approved_at
FROM public.user_profiles
WHERE role = 'super_admin';
