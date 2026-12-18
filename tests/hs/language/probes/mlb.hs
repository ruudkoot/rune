module M where
f :: Int -> ((Int, Char), (Int, Bool))
f x = let g y = (x, y) in (g 'a', g True)
