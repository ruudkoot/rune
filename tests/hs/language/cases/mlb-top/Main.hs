{-# LANGUAGE MonoLocalBinds #-}
module Main where
-- top is left monomorphic by Rule 1, so its type is not closed, and g, naming it, is not generalised
top = 1
f :: Int -> ((Char, Integer), (Bool, Integer))
f x = let g y = (y, top) in (g 'c', g True)
main :: IO ()
main = print (f 0)
