-- GADTSyntax: a constructor's signature with a `forall`, which needs
-- ExplicitForAll, which rhc does not have; GHC 9.4.7 refuses it without
-- ExplicitForAll too.
module Main (main) where

data T a where
  C :: forall a. a -> T a

main :: IO ()
main = case C () of C u -> print u
