{-# LANGUAGE Haskell2010, ExplicitForAll, NoRankNTypes #-}
-- RankNTypes on by -X, off by the header, the last step: `forall` heads a
-- signature's type alone (ExplicitForAll).
module Main (main) where

both :: (forall a. a -> a) -> (Int, Bool)
both f = (f 1, f True)

main :: IO ()
main = print (both id)
