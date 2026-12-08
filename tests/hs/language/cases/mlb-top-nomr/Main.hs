{-# LANGUAGE MonoLocalBinds, NoMonomorphismRestriction #-}
module Main where
-- top generalised, its type closed, so g, naming it, is generalised too
top = 1
f :: Int -> ((Char, Integer), (Bool, Integer))
f x = let g y = (y, top) in (g 'c', g True)
main :: IO ()
main = print (f 0)
