{-# LANGUAGE MonoLocalBinds #-}
module Main where
-- X1's monolocal.hs: under MonoLocalBinds g, which mentions the lambda-bound x, is not generalised
f :: Int -> ((Int, Int), (Int, Char))
f x = let g y = (x, y) in (g 1, g 'c')
main :: IO ()
main = print (f 0)
