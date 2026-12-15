-- RankNTypes of rank 3: a function whose argument takes a polymorphic
-- function, applied to a lambda and to a function of the top level. rhc
-- checks it and runs it on Core's interpreter; Core to Mid does not
-- compile it (a suspension of a function of a polymorphic argument, a
-- forall under `susp`, which Mid, predicative, does not take), unless the
-- simplifier removes the suspension. GHC 9.4.7 accepts it.
module Main (main) where

rank3 :: ((forall a. a -> a) -> Int) -> Int
rank3 k = k id

useBoth :: (forall a. a -> a) -> Int
useBoth f = f 4 + length (f "ab")

main :: IO ()
main = do
  print (rank3 (\f -> f 4 + length (f "ab")))
  print (rank3 useBoth)
