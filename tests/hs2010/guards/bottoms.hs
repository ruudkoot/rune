-- A pattern guard's test in Sestoft's trees at -O2 (D14's C) forces what the Report's order forces, and only once the
-- clause's patterns have matched: an argument the clause's patterns do not force stays unforced, and a bottom stays one
module Main where

f :: Maybe Int -> Maybe Int -> Int
f x y | Just a <- y = a
f (Just b) _ = b
f _ _ = 0

g :: Maybe Int -> Int
g m | Just _ <- m = 1
g _ = 2

main :: IO ()
main = do
  print (f undefined (Just 3))
  print (f (Just 4) Nothing)
  print (g (Just undefined))
  print (f Nothing undefined)
