module Main where
-- X1's monolocal.hs: Haskell 2010 generalises g, which mentions the lambda-bound x
f :: Int -> ((Int, Int), (Int, Char))
f x = let g y = (x, y) in (g 1, g 'c')
main :: IO ()
main = print (f 0)
