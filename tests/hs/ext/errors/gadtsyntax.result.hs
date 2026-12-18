-- GADTSyntax: a constructor whose result is the type at other than type
-- variables, a GADT's, which needs GADTs; GHC 9.4.7 refuses it too.
module Main (main) where

data T a where
  C :: Int -> T Int

main :: IO ()
main = case C 1 of C n -> print n
