{-# LANGUAGE MonoLocalBinds #-}
module Main where
-- g names nothing but its own variable: closed, so generalised
f :: Int -> ((Char, Char), (Bool, Bool), Int)
f x = let g y = (y, y) in (g 'c', g True, x)
main :: IO ()
main = print (f 0)
