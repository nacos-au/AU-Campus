import { cache } from "react";
import { createClient } from "@/lib/supabase/server";
import { digestFeatures } from "@/lib/features";
import { anyLiveWeeklyIssue } from "@/lib/weekly";
import type { WeeklyIssue } from "@/lib/types";

/**
 * Whether public chrome (nav / footer) should link to Weekly Issue.
 * Deduped per request via React cache.
 */
export const showPublicWeeklyNav = cache(async (): Promise<boolean> => {
  if (!digestFeatures.weekly) return false;
  const supabase = await createClient();
  const { data } = await supabase
    .from("weekly_issues")
    .select("status, scheduled_at")
    .in("status", ["published", "scheduled"]);
  return anyLiveWeeklyIssue(
    (data ?? []) as Pick<WeeklyIssue, "status" | "scheduled_at">[]
  );
});
