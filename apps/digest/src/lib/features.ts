/**
 * Soft feature gates for Digest.
 * Paused surfaces stay in the codebase but are hidden from nav / public UI.
 */
export const digestFeatures = {
  forum: false,
  talent: false,
  printEditions: false,
  publicLikes: true,
  /** Article discussions — kill switch for the whole site. */
  comments: true,
  adsenseFallback: false,
  /** Weekly feature stays on for newsroom; public nav only when a live issue exists. */
  weekly: true,
  /** Word of the Day — paused on the public homepage for now. */
  wordOfTheDay: false,
  /** Ads paused for now — AdSlots and advertise links stay gated off. */
  manualAds: false,
  breakingNews: true,
  /** Private draft share links — kill switch if anything goes wrong. */
  draftShare: true,
} as const;

/** Desks shown on the public site and homepage section blocks. */
export const PUBLIC_SECTION_SLUGS = [
  "academics",
  "campus",
  "sports",
  "technology",
] as const;

export type PublicSectionSlug = (typeof PUBLIC_SECTION_SLUGS)[number];

export function isPublicSectionSlug(slug: string): boolean {
  return (PUBLIC_SECTION_SLUGS as readonly string[]).includes(slug);
}
