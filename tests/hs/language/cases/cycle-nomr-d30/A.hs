module A (x) where
import B (y)
-- B's y, which B's restriction leaves monomorphic, takes Int from this use (D30)
x :: Int
x = y
