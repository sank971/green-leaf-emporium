# High CBD Shop — boutique CBD complète

Boutique CBD en vert clair, avec catalogue, espace admin, fournisseurs dropshipping et certificats d'analyse (COA) téléversables.

Note : le nom retenu est « High CBD Shop » (interprétation de « high bd shop ») — dites-moi si l'orthographe exacte diffère.

## Identité visuelle

- Palette vert naturel : vert sauge/olive clair, fonds crème, accents vert profond, typographie sobre et aérée.
- Logo créé pour la marque : feuille stylisée géométrique + nom, décliné en version claire/sombre et favicon.
- Design léger : beaucoup de blanc, cartes produits douces, coins arrondis, photos produit générées.

## Pages du site

- Accueil : bannière, mise en avant qualité/analyses, catégories, produits vedettes, réassurance (livraison, conformité, THC < 0,3 %).
- Boutique : liste filtrable par catégorie, taux de CBD, prix, recherche et tri.
- Catégories : Résines, Fleurs, Huiles, Accessoires.
- Fiche produit : galerie, variantes (poids/contenance) et prix, description, taux CBD/THC, origine, badge « Analysé en laboratoire », bouton de consultation/téléchargement du certificat.
- Panier et page de commande (récapitulatif + coordonnées ; le paiement en ligne s'ajoute dans un second temps).
- prix dégressif/quantité
- Pages légales et à propos, mentions de conformité et vérification d'âge à la première visite.

## Espace administrateur

- Connexion par e-mail/mot de passe + connexion Google.
- Tableau de bord : produits, catégories, stock, commandes.
- Ajout/édition de produits : photos, prix, variantes, taux de CBD, catégorie, statut publié/brouillon.
- Gestion des fournisseurs et des commandes reçues.
- integration directement depuis le site du fournisseur

## Dropshipping

- Espace fournisseur : chaque fournisseur voit et gère uniquement ses propres produits et commandes.
- Produits rattachés à un fournisseur, avec prix d'achat, délai et pays d'expédition.
- Commande envoyée automatiquement au fournisseur concerné (tableau de bord fournisseur + e-mail), avec suivi de statut : reçue, expédiée, livrée.
- Import en masse de catalogue fournisseur par fichier CSV.

## Certificats d'analyse (COA)

- Téléversement de PDF/images par l'administrateur et par les fournisseurs.
- Un ou plusieurs certificats par produit ou par lot, avec date d'analyse, laboratoire, numéro de lot.
- Validation par l'admin avant publication ; badge « Certifié » visible côté client uniquement si un certificat valide est publié.
- Consultation et téléchargement public du certificat depuis la fiche produit.

## Détails techniques

- Lovable Cloud (base de données + authentification + stockage de fichiers) pour produits, catégories, variantes, fournisseurs, commandes et certificats.
- Rôles stockés dans une table dédiée (`admin`, `supplier`, `customer`) avec vérification côté serveur ; règles d'accès (RLS) par rôle sur chaque table.
- Deux buckets de stockage : images produits (public) et certificats (public en lecture, écriture réservée admin/fournisseur).
- Lecture publique du catalogue via fonctions serveur TanStack Start ; espaces admin/fournisseur sous routes protégées.
- Panier en local, commandes enregistrées en base ; intégration de paiement (Stripe) prévue en étape suivante.

## Étapes suivantes possibles

- Paiement en ligne Stripe, e-mails transactionnels, codes promo, avis clients.