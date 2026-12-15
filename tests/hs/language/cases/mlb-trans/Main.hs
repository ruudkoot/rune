{-# LANGUAGE MonoLocalBinds #-}
module Main where
-- a names x, so its type is not closed, and g, naming a, is not generalised
f :: Int -> ((Char, Int), (Bool, Int))
f x = let a = x
          g y = (y, a)
      in (g 'c', g True)
main :: IO ()
main = print (f 0)
