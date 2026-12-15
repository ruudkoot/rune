{-# LANGUAGE NoMonomorphismRestriction #-}
module Main where
-- pattern bindings that are not simple, generalised with their contexts, at the top and in a let
Just inc = Just (+ 1)
(sq, _) = (\x -> x * x, ())
main :: IO ()
main = do
  print (inc (1 :: Int), inc 1.5, sq 3, sq 0.5)
  let [dbl] = [(* 2)]
  print (dbl (2 :: Int), dbl 2.25)
