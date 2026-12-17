{-# LANGUAGE Haskell2010, NoOrPatterns #-}
-- OrPatterns on by -X, off by the header, the last step.
module Main (main) where

f :: Maybe Int -> Bool
f (Nothing; Just 0) = True
f _ = False

main :: IO ()
main = print (f Nothing)
