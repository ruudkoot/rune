-- Under BangPatterns `!` with a space before it and none after it is a bang
-- (GHC's proposal 229), which an expression cannot have: `1 !2` is no
-- application of the operator, as Haskell 2010 reads it.
-- GHC 9.4.7 refuses it too: "Bang pattern in expression context: !2".
module Main (main) where

main :: IO ()
main = print (1 !2)
  where a ! b = a + b :: Int
