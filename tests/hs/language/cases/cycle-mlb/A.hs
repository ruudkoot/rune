{-# LANGUAGE MonoLocalBinds #-}
-- one cycle, one unit: A under MonoLocalBinds, B not
module A (fa, ca, ta) where
import B (tb)

-- g names x: not generalised, used at one type
fa :: Int -> (Int, Int)
fa x = let g y = x + y in (g 1, g 2)

-- g names nothing: generalised
ca :: ((Char, Char), (Bool, Bool))
ca = let g y = (y, y) in (g 'c', g True)

-- g names B's tb, another module's, which Rule 1 leaves monomorphic: closed all the same, generalised
ta :: Int -> (Char, Bool)
ta x = let g y = (y, tb) in (fst (g 'c'), fst (g True))
