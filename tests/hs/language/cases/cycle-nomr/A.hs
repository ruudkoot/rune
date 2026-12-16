{-# LANGUAGE NoMonomorphismRestriction #-}
-- one cycle, one unit: A without the restriction, B with it; each binding restricts by its own module
module A (big, h, z) where
import B (y, k)

-- generalised: an Int and an Integer
big = 2^64

-- one group with B's y, which restricts it: h is monomorphic
h n = if n > 0 then n * 2 else y

-- one group with B's k, which nothing restricts: z is generalised
z = k 1
