module B (fb) where
import A (fa)

fb :: Int -> ((Int, Int), (Int, Char))
fb x = let g y = (x, y) in (g 1, g 'c')
