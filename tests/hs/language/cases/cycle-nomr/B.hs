module B (y, k, small, smallInt) where
import A (h, z)

y = h 1

k n = if n > 0 then n else z

-- restricted: an Int, by smallInt
small = 2^64
smallInt :: Int
smallInt = small
