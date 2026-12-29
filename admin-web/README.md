# AntiBlocker Admin

Separate React website for the AntiBlocker administrator.

## Local setup
1. Copy `.env.example` to `.env.local`.
2. Set `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` (the project's publishable key).
3. Run `npm install` then `npm run dev`.

## Database setup
Run `supabase/admin_setup.sql` in Supabase Dashboard > SQL Editor. It creates a user profile directory, syncs Auth users into it, backfills existing accounts, and adds an RLS policy that lets only the authenticated email `chandanweb13@gmail.com` read the full directory.

Create the admin's Supabase Auth account for `chandanweb13@gmail.com` in Authentication > Users (invite/create user), then set a strong password. Do not put a service-role key in this website. The website URL itself may be public; only the authenticated allowlisted account can read protected data because access is also enforced by Supabase RLS.

Trial usage and subscription columns are currently placeholders. They will show real values only after the app's server-side trial and billing workflows are implemented.
