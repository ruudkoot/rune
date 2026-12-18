{-# LANGUAGE NoMonomorphismRestriction, MonoLocalBinds #-}
module Main where
f :: Int -> (Int, Double)
-- k names nothing, so it is closed, and without the restriction generalised
f x = let k = 1 in (k + x, k * 1.5)
main :: IO ()
main = print (f 2)
