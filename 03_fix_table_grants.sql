-- ============================================================================
-- HOSPITAL WATER MANAGEMENT SYSTEM
-- File: supabase/03_fix_table_grants.sql
-- Description: Grant required table & sequence privileges to `authenticated`
--              role so Row Level Security (RLS) policies can execute properly.
-- ============================================================================
-- Run this ONCE in Supabase SQL Editor if you encounter:
--   "permission denied for table user_profiles" (code 42501)
-- ============================================================================

GRANT USAGE ON SCHEMA public TO anon, authenticated;

-- User profiles & settings (client cannot directly INSERT/DELETE user_profiles)
GRANT SELECT, UPDATE ON public.user_profiles TO authenticated;
GRANT SELECT, UPDATE ON public.system_settings TO authenticated;

-- Operational & Super Admin extension tables (strictly guarded by RLS policies)
GRANT SELECT, INSERT, UPDATE, DELETE ON
    public.water_meters,
    public.electric_meters,
    public.chlorine_mixing,
    public.chlorine_dosing,
    public.water_quality,
    public.custom_fields,
    public.custom_tables,
    public.custom_menus,
    public.custom_records,
    public.backup_logs
TO authenticated;

-- Audit logs: read-only for Admin/Super Admin (written only by DB triggers)
GRANT SELECT ON public.audit_logs TO authenticated;

-- Sequences & RPC functions
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_login_email(TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_registration_availability(TEXT, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_branding() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_my_login() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_database_stats() TO authenticated;

-- Verify grants succeeded
SELECT table_name, string_agg(privilege_type, ', ' ORDER BY privilege_type) AS privileges
FROM information_schema.role_table_grants
WHERE grantee = 'authenticated' AND table_schema = 'public'
GROUP BY table_name
ORDER BY table_name;
