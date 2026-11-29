-- =============================================================================
-- Score: row level security for every remaining public table.
-- The app talks to Supabase with the public anon key, so a table without RLS
-- can be read AND written by anyone who opens the site. Idempotent.
--
-- Read: public for match data shown on the site. Keeper assignments are staff-only.
-- Write: admins + record keepers (private.can_manage_matches) for match data,
--        admins only for sports and keeper assignments.
-- team_elo_ratings is written by the match-completion trigger in the keeper's
-- session, so staff must keep write access there.
-- =============================================================================

-- Player club registrations (squads, jersey numbers, availability) -----------
ALTER TABLE public.player_sport_registry ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read player_sport_registry" ON public.player_sport_registry;
CREATE POLICY "Public read player_sport_registry" ON public.player_sport_registry
  FOR SELECT USING (true);
DROP POLICY IF EXISTS "Staff manage player_sport_registry" ON public.player_sport_registry;
CREATE POLICY "Staff manage player_sport_registry" ON public.player_sport_registry
  FOR ALL USING (private.can_manage_matches()) WITH CHECK (private.can_manage_matches());

-- Match day squads ------------------------------------------------------------
ALTER TABLE public.match_rosters ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read match_rosters" ON public.match_rosters;
CREATE POLICY "Public read match_rosters" ON public.match_rosters
  FOR SELECT USING (true);
DROP POLICY IF EXISTS "Staff manage match_rosters" ON public.match_rosters;
CREATE POLICY "Staff manage match_rosters" ON public.match_rosters
  FOR ALL USING (private.can_manage_matches()) WITH CHECK (private.can_manage_matches());

-- Live clock log (also on the realtime publication) ---------------------------
ALTER TABLE public.match_clock_logs ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read match_clock_logs" ON public.match_clock_logs;
CREATE POLICY "Public read match_clock_logs" ON public.match_clock_logs
  FOR SELECT USING (true);
DROP POLICY IF EXISTS "Staff manage match_clock_logs" ON public.match_clock_logs;
CREATE POLICY "Staff manage match_clock_logs" ON public.match_clock_logs
  FOR ALL USING (private.can_manage_matches()) WITH CHECK (private.can_manage_matches());

-- Track results ---------------------------------------------------------------
ALTER TABLE public.track_results ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read track_results" ON public.track_results;
CREATE POLICY "Public read track_results" ON public.track_results
  FOR SELECT USING (true);
DROP POLICY IF EXISTS "Staff manage track_results" ON public.track_results;
CREATE POLICY "Staff manage track_results" ON public.track_results
  FOR ALL USING (private.can_manage_matches()) WITH CHECK (private.can_manage_matches());

-- Elo ratings (written by the match-completion trigger as the keeper) --------
ALTER TABLE public.team_elo_ratings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read team_elo_ratings" ON public.team_elo_ratings;
CREATE POLICY "Public read team_elo_ratings" ON public.team_elo_ratings
  FOR SELECT USING (true);
DROP POLICY IF EXISTS "Staff manage team_elo_ratings" ON public.team_elo_ratings;
CREATE POLICY "Staff manage team_elo_ratings" ON public.team_elo_ratings
  FOR ALL USING (private.can_manage_matches()) WITH CHECK (private.can_manage_matches());

-- Sports lookup (seeded by admins / SQL editor) -------------------------------
ALTER TABLE public.sports ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read sports" ON public.sports;
CREATE POLICY "Public read sports" ON public.sports
  FOR SELECT USING (true);
DROP POLICY IF EXISTS "Admins manage sports" ON public.sports;
CREATE POLICY "Admins manage sports" ON public.sports
  FOR ALL USING (private.is_score_admin()) WITH CHECK (private.is_score_admin());

-- Keeper assignments: who covers which event. Contains user ids, not public. --
ALTER TABLE public.record_keeper_assignments ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Staff read record_keeper_assignments" ON public.record_keeper_assignments;
CREATE POLICY "Staff read record_keeper_assignments" ON public.record_keeper_assignments
  FOR SELECT USING (private.can_manage_matches());
DROP POLICY IF EXISTS "Admins manage record_keeper_assignments" ON public.record_keeper_assignments;
CREATE POLICY "Admins manage record_keeper_assignments" ON public.record_keeper_assignments
  FOR ALL USING (private.is_score_admin()) WITH CHECK (private.is_score_admin());

-- Verification: should return zero rows. Any table listed here is still open.
SELECT c.relname AS table_without_rls
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relkind = 'r'
  AND NOT c.relrowsecurity
ORDER BY 1;
