{-# LANGUAGE MonoLocalBinds #-}
-- one cycle: A under MonoLocalBinds refuses its local group at two types; B's same group is generalised
module A (fa) where
import B (fb)

fa :: Int -> ((Int, Int), (Int, Char))
fa x = let g y = (x, y) in (g 1, g 'c')
