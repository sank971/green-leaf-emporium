import { supabase } from "@/integrations/supabase/client";

export type Category = {
  id: string;
  slug: string;
  name: string;
  description: string | null;
  image_url: string | null;
  sort_order: number;
};

export type Variant = {
  id: string;
  label: string;
  price_cents: number;
  purchase_price_cents: number | null;
  stock: number;
  sort_order: number;
  price_tiers: { id: string; min_quantity: number; price_cents: number }[];
};

export type Certificate = {
  id: string;
  lab_name: string;
  batch_number: string | null;
  analysis_date: string | null;
  file_url: string;
  file_name: string | null;
  status: string;
};

export type Product = {
  id: string;
  slug: string;
  name: string;
  short_description: string | null;
  description: string | null;
  category_id: string | null;
  supplier_id: string | null;
  cbd_rate: number | null;
  thc_rate: number | null;
  origin: string | null;
  image_url: string | null;
  status: string;
  featured: boolean;
  categories?: { name: string; slug: string } | null;
  product_variants: Variant[];
  certificates: Certificate[];
};

const PRODUCT_SELECT = `
  id, slug, name, short_description, description, category_id, supplier_id,
  cbd_rate, thc_rate, origin, image_url, status, featured,
  categories ( name, slug ),
  product_variants ( id, label, price_cents, purchase_price_cents, stock, sort_order,
    price_tiers ( id, min_quantity, price_cents ) ),
  certificates ( id, lab_name, batch_number, analysis_date, file_url, file_name, status )
`;

export async function fetchCategories(): Promise<Category[]> {
  const { data, error } = await supabase.from("categories").select("*").order("sort_order");
  if (error) throw error;
  return (data ?? []) as Category[];
}

export async function fetchProducts(): Promise<Product[]> {
  const { data, error } = await supabase
    .from("products")
    .select(PRODUCT_SELECT)
    .eq("status", "published")
    .order("created_at");
  if (error) throw error;
  return (data ?? []) as unknown as Product[];
}

export async function fetchProductBySlug(slug: string): Promise<Product | null> {
  const { data, error } = await supabase
    .from("products")
    .select(PRODUCT_SELECT)
    .eq("slug", slug)
    .maybeSingle();
  if (error) throw error;
  return (data as unknown as Product) ?? null;
}

export function sortedVariants(product: Product): Variant[] {
  return [...(product.product_variants ?? [])].sort((a, b) => a.sort_order - b.sort_order);
}

export function fromPriceCents(product: Product): number | null {
  const variants = product.product_variants ?? [];
  if (variants.length === 0) return null;
  return Math.min(...variants.map((v) => v.price_cents));
}

export function hasApprovedCertificate(product: Product): boolean {
  return (product.certificates ?? []).some((c) => c.status === "approved");
}
