-- GADTSyntax: a constructor whose result is another type than the one
-- declared; GHC 9.4.7 refuses it too.
module Main (main) where

data T a where
  C :: a -> Maybe a

main :: IO ()
main = print 1
