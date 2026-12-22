-- Remove unused legacy public signup trigger duplicates. The live
-- auth.users trigger calls private.handle_new_user(); these public copies
-- have no table/trigger dependencies and only produce security-advisor noise.
drop function if exists public.handle_new_user();
drop function if exists public.handle_new_auth_user();
