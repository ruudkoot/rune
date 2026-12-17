-- GADTSyntax: a constructor whose field has a type variable its result has
-- not, an existential one, which needs ExistentialQuantification or GADTs;
-- GHC 9.4.7 refuses it too.
module Main (main) where

data T a where
  C :: b -> T a

main :: IO ()
main = case C () of C _ -> print 1
