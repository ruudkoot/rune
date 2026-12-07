-- Without GADTSyntax a `data` declaration gives its constructors after `=`
-- (4.2.1). GHC 9.4.7 refuses it too.
module Main (main) where

data T a where
  C :: a -> T a

main :: IO ()
main = case C () of C u -> print u
