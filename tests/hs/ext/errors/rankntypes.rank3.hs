-- RankNTypes of rank 3: a function whose argument takes a polymorphic
-- function, applied to a lambda and to a function of the top level. rhc
-- checks it (its .typecheck-ok) and runs it on Core's interpreter; Core
-- to Mid refuses it, "rhc cannot compile this yet": a suspension of a
-- function of a polymorphic argument, a forall under `susp`, which Mid,
-- predicative, does not take (the lead's ruling for M26b: a recorded
-- limit, no Mid change in the haskell2010 roadmap), unless the simplifier
-- at -O2 removes the suspension. GHC 9.4.7 accepts it.
module Main (main) where

rank3 :: ((forall a. a -> a) -> Int) -> Int
rank3 k = k id

useBoth :: (forall a. a -> a) -> Int
useBoth f = f 4 + length (f "ab")

main :: IO ()
main = do
  print (rank3 (\f -> f 4 + length (f "ab")))
  print (rank3 useBoth)
