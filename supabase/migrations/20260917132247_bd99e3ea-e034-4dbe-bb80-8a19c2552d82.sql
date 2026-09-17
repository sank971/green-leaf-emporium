CREATE POLICY "images read authenticated" ON storage.objects FOR SELECT TO authenticated USING (bucket_id = 'product-images');
CREATE POLICY "images write staff" ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'product-images' AND (public.has_role(auth.uid(), 'admin') OR public.has_role(auth.uid(), 'supplier')));
CREATE POLICY "images update staff" ON storage.objects FOR UPDATE TO authenticated USING (bucket_id = 'product-images' AND (public.has_role(auth.uid(), 'admin') OR public.has_role(auth.uid(), 'supplier')));
CREATE POLICY "images delete admin" ON storage.objects FOR DELETE TO authenticated USING (bucket_id = 'product-images' AND public.has_role(auth.uid(), 'admin'));

CREATE POLICY "coa read authenticated" ON storage.objects FOR SELECT TO authenticated USING (bucket_id = 'certificates');
CREATE POLICY "coa write staff" ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'certificates' AND (public.has_role(auth.uid(), 'admin') OR public.has_role(auth.uid(), 'supplier')));
CREATE POLICY "coa delete admin" ON storage.objects FOR DELETE TO authenticated USING (bucket_id = 'certificates' AND public.has_role(auth.uid(), 'admin'));