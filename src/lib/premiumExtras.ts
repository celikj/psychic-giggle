/**
 * Decision D4 (roadmap): the redesigned shield and the total "stopped you"
 * count are free for everyone; the custom shield message, the shield color
 * themes and the per-day weekly breakdown are Premium extras.
 *
 * Every one of those extras asks this one gate, so who gets them is decided
 * in exactly one place. Flipping the flag to `false` would hand the extras to
 * free users too, without touching any screen.
 */
export const PREMIUM_EXTRAS_REQUIRE_PREMIUM = true;

/** True when this user may use the Premium extras (D4). */
export function hasPremiumExtras(isPremium: boolean): boolean {
  return isPremium || !PREMIUM_EXTRAS_REQUIRE_PREMIUM;
}
