{-# LANGUAGE Haskell2010 #-}
-- one cycle, one unit: A of Haskell 2010, whose k uses p, a signed variable of B's pattern binding, B of 98, whose
-- pattern binding uses k: k's use makes no dependency (4.5.1 of 2010, D16's (i)), so k is typed alone, p at its
-- signature, before B's binding
module A (k) where
import B (p)

k = (p 'c', p True)
