export function formatPrice(cents: number): string {
  return new Intl.NumberFormat("fr-FR", { style: "currency", currency: "EUR" }).format(cents / 100);
}

export type PriceTier = { min_quantity: number; price_cents: number };

/** Prix unitaire en tenant compte des paliers dégressifs. */
export function unitPriceFor(basePriceCents: number, tiers: PriceTier[] | null | undefined, quantity: number): number {
  if (!tiers || tiers.length === 0) return basePriceCents;
  const applicable = tiers
    .filter((t) => quantity >= t.min_quantity)
    .sort((a, b) => b.min_quantity - a.min_quantity)[0];
  return applicable ? applicable.price_cents : basePriceCents;
}

export function formatDate(value: string | null | undefined): string {
  if (!value) return "—";
  return new Intl.DateTimeFormat("fr-FR", { dateStyle: "long" }).format(new Date(value));
}
