module B (tb, fb) where
import A (fa)

tb = 1

-- g names x, generalised, as Haskell 2010 does
fb :: Int -> ((Int, Int), (Int, Char))
fb x = let g y = (x, y) in (fst (fa x), g 1) `seq` (g 1, g 'c')
