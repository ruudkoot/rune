{-# LANGUAGE MonoLocalBinds #-}
module Main where
-- a's signature makes it closed, so g, naming a, is generalised
f :: Int -> ((Char, Int), (Bool, Int))
f x = let a :: Int
          a = x
          g y = (y, a)
      in (g 'c', g True)
main :: IO ()
main = print (f 0)
