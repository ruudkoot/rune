-- GADTSyntax: a constructor with a context, which needs
-- ExistentialQuantification or GADTs; GHC 9.4.7 refuses it too.
module Main (main) where

data T a where
  C :: Eq a => a -> T a

main :: IO ()
main = case C () of C u -> print u
