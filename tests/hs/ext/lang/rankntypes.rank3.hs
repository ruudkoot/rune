-- RankNTypes of rank 3: a function whose argument takes a polymorphic
-- function, applied to a lambda and to a function of the top level. Its
-- lazy argument is a suspension of a function of a polytype's argument,
-- which Mid, impredicative, takes (the mid-proposals roadmap's D1 and
-- M1; until then Core to Mid refused it, "rhc cannot compile this yet",
-- unless the simplifier at -O2 removed the suspension). GHC 9.4.7 prints
-- the same.
module Main (main) where

rank3 :: ((forall a. a -> a) -> Int) -> Int
rank3 k = k id

useBoth :: (forall a. a -> a) -> Int
useBoth f = f 4 + length (f "ab")

main :: IO ()
main = do
  print (rank3 (\f -> f 4 + length (f "ab")))
  print (rank3 useBoth)
