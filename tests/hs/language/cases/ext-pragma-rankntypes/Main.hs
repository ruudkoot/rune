{-# LANGUAGE Haskell2010, RankNTypes #-}
-- RankNTypes on by the header of a module of Haskell 2010.
module Main (main) where

both :: (forall a. a -> a) -> (Int, Bool)
both f = (f 1, f True)

main :: IO ()
main = print (both id)
