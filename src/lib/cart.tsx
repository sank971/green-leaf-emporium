import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from "react";
import { unitPriceFor, type PriceTier } from "./format";

export type CartLine = {
  variantId: string;
  productId: string;
  supplierId: string | null;
  slug: string;
  productName: string;
  variantLabel: string;
  basePriceCents: number;
  tiers: PriceTier[];
  imageUrl: string | null;
  quantity: number;
};

type CartContextValue = {
  lines: CartLine[];
  addLine: (line: Omit<CartLine, "quantity">, quantity: number) => void;
  setQuantity: (variantId: string, quantity: number) => void;
  removeLine: (variantId: string) => void;
  clear: () => void;
  count: number;
  totalCents: number;
};

const CartContext = createContext<CartContextValue | null>(null);
const STORAGE_KEY = "hcs-cart-v1";

export function CartProvider({ children }: { children: ReactNode }) {
  const [lines, setLines] = useState<CartLine[]>([]);
  const [hydrated, setHydrated] = useState(false);

  useEffect(() => {
    try {
      const raw = localStorage.getItem(STORAGE_KEY);
      if (raw) setLines(JSON.parse(raw) as CartLine[]);
    } catch {
      /* panier illisible : on repart d'un panier vide */
    }
    setHydrated(true);
  }, []);

  useEffect(() => {
    if (!hydrated) return;
    localStorage.setItem(STORAGE_KEY, JSON.stringify(lines));
  }, [lines, hydrated]);

  const value = useMemo<CartContextValue>(() => {
    const totalCents = lines.reduce(
      (sum, l) => sum + unitPriceFor(l.basePriceCents, l.tiers, l.quantity) * l.quantity,
      0,
    );
    return {
      lines,
      count: lines.reduce((sum, l) => sum + l.quantity, 0),
      totalCents,
      addLine: (line, quantity) =>
        setLines((current) => {
          const existing = current.find((l) => l.variantId === line.variantId);
          if (existing) {
            return current.map((l) =>
              l.variantId === line.variantId ? { ...l, quantity: l.quantity + quantity } : l,
            );
          }
          return [...current, { ...line, quantity }];
        }),
      setQuantity: (variantId, quantity) =>
        setLines((current) =>
          quantity <= 0
            ? current.filter((l) => l.variantId !== variantId)
            : current.map((l) => (l.variantId === variantId ? { ...l, quantity } : l)),
        ),
      removeLine: (variantId) => setLines((current) => current.filter((l) => l.variantId !== variantId)),
      clear: () => setLines([]),
    };
  }, [lines]);

  return <CartContext.Provider value={value}>{children}</CartContext.Provider>;
}

export function useCart() {
  const ctx = useContext(CartContext);
  if (!ctx) throw new Error("useCart doit être utilisé dans CartProvider");
  return ctx;
}
