-- ROLES
CREATE TYPE public.app_role AS ENUM ('admin', 'supplier', 'customer');

CREATE TABLE public.profiles (
  id UUID PRIMARY KEY,
  email TEXT,
  full_name TEXT,
  company TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE ON public.profiles TO authenticated;
GRANT ALL ON public.profiles TO service_role;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.user_roles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL,
  role public.app_role NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, role)
);
GRANT SELECT ON public.user_roles TO authenticated;
GRANT ALL ON public.user_roles TO service_role;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.has_role(_user_id UUID, _role public.app_role)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _user_id AND role = _role)
$$;

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  is_first BOOLEAN;
BEGIN
  INSERT INTO public.profiles (id, email, full_name)
  VALUES (NEW.id, NEW.email, NEW.raw_user_meta_data ->> 'full_name')
  ON CONFLICT (id) DO NOTHING;

  SELECT NOT EXISTS (SELECT 1 FROM public.user_roles WHERE role = 'admin') INTO is_first;

  INSERT INTO public.user_roles (user_id, role)
  VALUES (NEW.id, CASE WHEN is_first THEN 'admin'::public.app_role ELSE 'customer'::public.app_role END)
  ON CONFLICT DO NOTHING;

  RETURN NEW;
END;
$$;

CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

CREATE POLICY "own profile read" ON public.profiles FOR SELECT TO authenticated USING (auth.uid() = id OR public.has_role(auth.uid(), 'admin'));
CREATE POLICY "own profile update" ON public.profiles FOR UPDATE TO authenticated USING (auth.uid() = id) WITH CHECK (auth.uid() = id);
CREATE POLICY "own roles read" ON public.user_roles FOR SELECT TO authenticated USING (auth.uid() = user_id OR public.has_role(auth.uid(), 'admin'));

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = public AS $$
BEGIN NEW.updated_at = now(); RETURN NEW; END; $$;

-- SUPPLIERS
CREATE TABLE public.suppliers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  slug TEXT NOT NULL UNIQUE,
  contact_email TEXT,
  website TEXT,
  country TEXT NOT NULL DEFAULT 'France',
  shipping_delay_days INTEGER NOT NULL DEFAULT 3,
  owner_id UUID,
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.suppliers TO authenticated;
GRANT ALL ON public.suppliers TO service_role;
ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;
CREATE POLICY "suppliers admin all" ON public.suppliers FOR ALL TO authenticated USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "suppliers own read" ON public.suppliers FOR SELECT TO authenticated USING (owner_id = auth.uid());
CREATE POLICY "suppliers own update" ON public.suppliers FOR UPDATE TO authenticated USING (owner_id = auth.uid()) WITH CHECK (owner_id = auth.uid());

CREATE OR REPLACE FUNCTION public.owns_supplier(_supplier_id UUID)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.suppliers WHERE id = _supplier_id AND owner_id = auth.uid())
$$;

-- CATEGORIES
CREATE TABLE public.categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  description TEXT,
  image_url TEXT,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT ON public.categories TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.categories TO authenticated;
GRANT ALL ON public.categories TO service_role;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
CREATE POLICY "categories public read" ON public.categories FOR SELECT USING (true);
CREATE POLICY "categories admin write" ON public.categories FOR ALL TO authenticated USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));

-- PRODUCTS
CREATE TABLE public.products (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  short_description TEXT,
  description TEXT,
  category_id UUID REFERENCES public.categories(id) ON DELETE SET NULL,
  supplier_id UUID REFERENCES public.suppliers(id) ON DELETE SET NULL,
  cbd_rate NUMERIC(5,2),
  thc_rate NUMERIC(5,2),
  origin TEXT,
  image_url TEXT,
  gallery JSONB NOT NULL DEFAULT '[]'::jsonb,
  status TEXT NOT NULL DEFAULT 'draft',
  featured BOOLEAN NOT NULL DEFAULT false,
  created_by UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT ON public.products TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.products TO authenticated;
GRANT ALL ON public.products TO service_role;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
CREATE TRIGGER products_updated_at BEFORE UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE POLICY "products public read" ON public.products FOR SELECT USING (status = 'published');
CREATE POLICY "products admin all" ON public.products FOR ALL TO authenticated USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "products supplier read" ON public.products FOR SELECT TO authenticated USING (public.owns_supplier(supplier_id));
CREATE POLICY "products supplier insert" ON public.products FOR INSERT TO authenticated WITH CHECK (public.owns_supplier(supplier_id));
CREATE POLICY "products supplier update" ON public.products FOR UPDATE TO authenticated USING (public.owns_supplier(supplier_id)) WITH CHECK (public.owns_supplier(supplier_id));
CREATE POLICY "products supplier delete" ON public.products FOR DELETE TO authenticated USING (public.owns_supplier(supplier_id));

-- VARIANTS
CREATE TABLE public.product_variants (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
  label TEXT NOT NULL,
  price_cents INTEGER NOT NULL,
  purchase_price_cents INTEGER,
  stock INTEGER NOT NULL DEFAULT 0,
  sku TEXT,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT ON public.product_variants TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.product_variants TO authenticated;
GRANT ALL ON public.product_variants TO service_role;
ALTER TABLE public.product_variants ENABLE ROW LEVEL SECURITY;
CREATE POLICY "variants public read" ON public.product_variants FOR SELECT USING (EXISTS (SELECT 1 FROM public.products p WHERE p.id = product_id AND p.status = 'published'));
CREATE POLICY "variants admin all" ON public.product_variants FOR ALL TO authenticated USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "variants supplier all" ON public.product_variants FOR ALL TO authenticated
  USING (EXISTS (SELECT 1 FROM public.products p WHERE p.id = product_id AND public.owns_supplier(p.supplier_id)))
  WITH CHECK (EXISTS (SELECT 1 FROM public.products p WHERE p.id = product_id AND public.owns_supplier(p.supplier_id)));

-- PRICE TIERS
CREATE TABLE public.price_tiers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  variant_id UUID NOT NULL REFERENCES public.product_variants(id) ON DELETE CASCADE,
  min_quantity INTEGER NOT NULL,
  price_cents INTEGER NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT ON public.price_tiers TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.price_tiers TO authenticated;
GRANT ALL ON public.price_tiers TO service_role;
ALTER TABLE public.price_tiers ENABLE ROW LEVEL SECURITY;
CREATE POLICY "tiers public read" ON public.price_tiers FOR SELECT USING (EXISTS (SELECT 1 FROM public.product_variants v JOIN public.products p ON p.id = v.product_id WHERE v.id = variant_id AND p.status = 'published'));
CREATE POLICY "tiers admin all" ON public.price_tiers FOR ALL TO authenticated USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "tiers supplier all" ON public.price_tiers FOR ALL TO authenticated
  USING (EXISTS (SELECT 1 FROM public.product_variants v JOIN public.products p ON p.id = v.product_id WHERE v.id = variant_id AND public.owns_supplier(p.supplier_id)))
  WITH CHECK (EXISTS (SELECT 1 FROM public.product_variants v JOIN public.products p ON p.id = v.product_id WHERE v.id = variant_id AND public.owns_supplier(p.supplier_id)));

-- CERTIFICATES
CREATE TABLE public.certificates (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
  supplier_id UUID REFERENCES public.suppliers(id) ON DELETE SET NULL,
  lab_name TEXT NOT NULL,
  batch_number TEXT,
  analysis_date DATE,
  file_url TEXT NOT NULL,
  file_name TEXT,
  status TEXT NOT NULL DEFAULT 'pending',
  uploaded_by UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT ON public.certificates TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.certificates TO authenticated;
GRANT ALL ON public.certificates TO service_role;
ALTER TABLE public.certificates ENABLE ROW LEVEL SECURITY;
CREATE POLICY "certificates public read" ON public.certificates FOR SELECT USING (status = 'approved' AND EXISTS (SELECT 1 FROM public.products p WHERE p.id = product_id AND p.status = 'published'));
CREATE POLICY "certificates admin all" ON public.certificates FOR ALL TO authenticated USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "certificates supplier read" ON public.certificates FOR SELECT TO authenticated USING (public.owns_supplier(supplier_id));
CREATE POLICY "certificates supplier insert" ON public.certificates FOR INSERT TO authenticated WITH CHECK (public.owns_supplier(supplier_id) AND status = 'pending');
CREATE POLICY "certificates supplier delete" ON public.certificates FOR DELETE TO authenticated USING (public.owns_supplier(supplier_id) AND status <> 'approved');

-- ORDERS
CREATE TABLE public.orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_number TEXT NOT NULL UNIQUE DEFAULT ('HCS-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))),
  user_id UUID,
  customer_name TEXT NOT NULL,
  customer_email TEXT NOT NULL,
  phone TEXT,
  address TEXT NOT NULL,
  postal_code TEXT NOT NULL,
  city TEXT NOT NULL,
  country TEXT NOT NULL DEFAULT 'France',
  notes TEXT,
  total_cents INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'received',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT INSERT ON public.orders TO anon;
GRANT SELECT, INSERT, UPDATE ON public.orders TO authenticated;
GRANT ALL ON public.orders TO service_role;
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
CREATE TRIGGER orders_updated_at BEFORE UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE POLICY "orders anyone insert" ON public.orders FOR INSERT WITH CHECK (true);
CREATE POLICY "orders own read" ON public.orders FOR SELECT TO authenticated USING (user_id = auth.uid());
CREATE POLICY "orders admin all" ON public.orders FOR ALL TO authenticated USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));

CREATE TABLE public.order_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  product_id UUID REFERENCES public.products(id) ON DELETE SET NULL,
  variant_id UUID REFERENCES public.product_variants(id) ON DELETE SET NULL,
  supplier_id UUID REFERENCES public.suppliers(id) ON DELETE SET NULL,
  product_name TEXT NOT NULL,
  variant_label TEXT NOT NULL,
  unit_price_cents INTEGER NOT NULL,
  quantity INTEGER NOT NULL,
  supplier_status TEXT NOT NULL DEFAULT 'received',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT INSERT ON public.order_items TO anon;
GRANT SELECT, INSERT, UPDATE ON public.order_items TO authenticated;
GRANT ALL ON public.order_items TO service_role;
ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;
CREATE POLICY "order items anyone insert" ON public.order_items FOR INSERT WITH CHECK (true);
CREATE POLICY "order items own read" ON public.order_items FOR SELECT TO authenticated USING (EXISTS (SELECT 1 FROM public.orders o WHERE o.id = order_id AND o.user_id = auth.uid()));
CREATE POLICY "order items admin all" ON public.order_items FOR ALL TO authenticated USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "order items supplier read" ON public.order_items FOR SELECT TO authenticated USING (public.owns_supplier(supplier_id));
CREATE POLICY "order items supplier update" ON public.order_items FOR UPDATE TO authenticated USING (public.owns_supplier(supplier_id)) WITH CHECK (public.owns_supplier(supplier_id));

-- SEED
INSERT INTO public.categories (id, slug, name, description, image_url, sort_order) VALUES
  ('11111111-1111-4111-8111-000000000001', 'fleurs', 'Fleurs CBD', 'Fleurs cultivées en indoor et greenhouse, séchées lentement.', '/products/fleurs.jpg', 1),
  ('11111111-1111-4111-8111-000000000002', 'resines', 'Résines CBD', 'Résines artisanales pressées à froid, riches en terpènes.', '/products/resines.jpg', 2),
  ('11111111-1111-4111-8111-000000000003', 'huiles', 'Huiles CBD', 'Huiles full spectrum et broad spectrum dosées avec précision.', '/products/huiles.jpg', 3),
  ('11111111-1111-4111-8111-000000000004', 'accessoires', 'Accessoires', 'Grinders, bocaux et accessoires pour conserver vos produits.', '/products/accessoires.jpg', 4);

INSERT INTO public.suppliers (id, name, slug, contact_email, website, country, shipping_delay_days) VALUES
  ('22222222-2222-4222-8222-000000000001', 'Alpes Hemp Farm', 'alpes-hemp-farm', 'contact@alpeshempfarm.example', 'https://alpeshempfarm.example', 'France', 2),
  ('22222222-2222-4222-8222-000000000002', 'Swiss Green Lab', 'swiss-green-lab', 'orders@swissgreenlab.example', 'https://swissgreenlab.example', 'Suisse', 4);

INSERT INTO public.products (id, slug, name, short_description, description, category_id, supplier_id, cbd_rate, thc_rate, origin, image_url, status, featured) VALUES
  ('33333333-3333-4333-8333-000000000001', 'amnesia-haze', 'Amnesia Haze', 'Fleur indoor agrumes et pin', 'Fleur indoor cultivée en France, séchage lent de 21 jours. Arômes d''agrumes et de pin, effet clair et léger.', '11111111-1111-4111-8111-000000000001', '22222222-2222-4222-8222-000000000001', 18.50, 0.20, 'France', '/products/fleurs.jpg', 'published', true),
  ('33333333-3333-4333-8333-000000000002', 'purple-haze', 'Purple Haze', 'Fleur greenhouse fruits rouges', 'Fleur greenhouse aux notes de fruits rouges et de violette, parfaite en infusion ou en vaporisation.', '11111111-1111-4111-8111-000000000001', '22222222-2222-4222-8222-000000000001', 14.00, 0.20, 'France', '/products/fleurs.jpg', 'published', false),
  ('33333333-3333-4333-8333-000000000003', 'orange-bud', 'Orange Bud', 'Fleur outdoor douce et fruitée', 'Fleur outdoor cultivée au soleil, notes d''orange douce, idéale en fin de journée.', '11111111-1111-4111-8111-000000000001', '22222222-2222-4222-8222-000000000002', 11.50, 0.20, 'Suisse', '/products/fleurs.jpg', 'published', false),
  ('33333333-3333-4333-8333-000000000004', 'charas-artisanal', 'Charas Artisanal', 'Résine roulée à la main', 'Résine travaillée à la main, texture souple, arômes épicés et boisés.', '11111111-1111-4111-8111-000000000002', '22222222-2222-4222-8222-000000000001', 24.00, 0.25, 'France', '/products/resines.jpg', 'published', true),
  ('33333333-3333-4333-8333-000000000005', 'jelly-hash', 'Jelly Hash', 'Résine fondante haute teneur', 'Résine fondante pressée à froid, très riche en terpènes, texture souple.', '11111111-1111-4111-8111-000000000002', '22222222-2222-4222-8222-000000000002', 32.00, 0.25, 'Suisse', '/products/resines.jpg', 'published', false),
  ('33333333-3333-4333-8333-000000000006', 'huile-full-spectrum-10', 'Huile Full Spectrum 10%', 'Huile MCT 10 ml', 'Huile full spectrum sur base MCT de coco, extraction CO2 supercritique, flacon compte-gouttes gradué.', '11111111-1111-4111-8111-000000000003', '22222222-2222-4222-8222-000000000001', 10.00, 0.20, 'France', '/products/huiles.jpg', 'published', true),
  ('33333333-3333-4333-8333-000000000007', 'huile-broad-spectrum-20', 'Huile Broad Spectrum 20%', 'Huile sans THC 10 ml', 'Huile broad spectrum sans THC, goût neutre, idéale pour un usage quotidien.', '11111111-1111-4111-8111-000000000003', '22222222-2222-4222-8222-000000000002', 20.00, 0.00, 'Suisse', '/products/huiles.jpg', 'published', false),
  ('33333333-3333-4333-8333-000000000008', 'grinder-ceramique', 'Grinder céramique', 'Grinder 4 parties', 'Grinder céramique 4 parties avec tamis, finition mate vert sauge.', '11111111-1111-4111-8111-000000000004', '22222222-2222-4222-8222-000000000001', NULL, NULL, 'France', '/products/accessoires.jpg', 'published', false);

INSERT INTO public.product_variants (id, product_id, label, price_cents, purchase_price_cents, stock, sort_order) VALUES
  ('44444444-4444-4444-8444-000000000001', '33333333-3333-4333-8333-000000000001', '3 g', 1800, 900, 40, 1),
  ('44444444-4444-4444-8444-000000000002', '33333333-3333-4333-8333-000000000001', '10 g', 4900, 2400, 25, 2),
  ('44444444-4444-4444-8444-000000000003', '33333333-3333-4333-8333-000000000002', '3 g', 1500, 750, 30, 1),
  ('44444444-4444-4444-8444-000000000004', '33333333-3333-4333-8333-000000000002', '10 g', 4200, 2000, 18, 2),
  ('44444444-4444-4444-8444-000000000005', '33333333-3333-4333-8333-000000000003', '5 g', 1900, 950, 22, 1),
  ('44444444-4444-4444-8444-000000000006', '33333333-3333-4333-8333-000000000004', '2 g', 2200, 1100, 15, 1),
  ('44444444-4444-4444-8444-000000000007', '33333333-3333-4333-8333-000000000004', '5 g', 4900, 2400, 10, 2),
  ('44444444-4444-4444-8444-000000000008', '33333333-3333-4333-8333-000000000005', '2 g', 2900, 1400, 12, 1),
  ('44444444-4444-4444-8444-000000000009', '33333333-3333-4333-8333-000000000006', '10 ml', 3400, 1600, 50, 1),
  ('44444444-4444-4444-8444-000000000010', '33333333-3333-4333-8333-000000000007', '10 ml', 5900, 2900, 35, 1),
  ('44444444-4444-4444-8444-000000000011', '33333333-3333-4333-8333-000000000008', 'Unité', 2400, 1000, 60, 1);

INSERT INTO public.price_tiers (variant_id, min_quantity, price_cents) VALUES
  ('44444444-4444-4444-8444-000000000001', 3, 1620),
  ('44444444-4444-4444-8444-000000000001', 5, 1440),
  ('44444444-4444-4444-8444-000000000002', 3, 4400),
  ('44444444-4444-4444-8444-000000000006', 3, 1980),
  ('44444444-4444-4444-8444-000000000009', 2, 3100),
  ('44444444-4444-4444-8444-000000000009', 4, 2900);

INSERT INTO public.certificates (product_id, supplier_id, lab_name, batch_number, analysis_date, file_url, file_name, status) VALUES
  ('33333333-3333-4333-8333-000000000001', '22222222-2222-4222-8222-000000000001', 'Laboratoire Phytocontrol', 'AH-2405', '2026-05-12', 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf', 'coa-amnesia-haze.pdf', 'approved'),
  ('33333333-3333-4333-8333-000000000004', '22222222-2222-4222-8222-000000000001', 'Laboratoire Phytocontrol', 'CH-2403', '2026-04-03', 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf', 'coa-charas.pdf', 'approved'),
  ('33333333-3333-4333-8333-000000000006', '22222222-2222-4222-8222-000000000001', 'Eurofins', 'HF-2406', '2026-06-18', 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf', 'coa-huile-10.pdf', 'approved'),
  ('33333333-3333-4333-8333-000000000007', '22222222-2222-4222-8222-000000000002', 'Swiss Cannabis Lab', 'BS-2402', '2026-02-27', 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf', 'coa-huile-20.pdf', 'approved');