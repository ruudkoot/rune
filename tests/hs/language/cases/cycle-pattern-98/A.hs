-- one cycle, one unit: A of Haskell 98, whose k uses p, a signed variable of B's pattern binding, B of 2010, whose
-- pattern binding uses k: k's use is a dependency (4.5.1 of 98), so k and the pattern binding are one group, in
-- which p is monomorphic (R21(c)), and k's two uses clash
module A (k) where
import B (p)

k = (p 'c', p True)
