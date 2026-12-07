-- Without LambdaCase, `case` after a lambda's `\` is no pattern (3.3).
-- GHC 9.4.7 refuses it too.
module Main (main) where

f :: Maybe Int -> Int
f = \case
  Nothing -> 0
  Just n -> n

main :: IO ()
main = print (f Nothing)
