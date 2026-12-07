-- LambdaCase: a `\case` with no alternatives is EmptyCase's, which rhc does
-- not have (GHC 9.4.7: "Use EmptyCase to allow this").
module Main (main) where

f :: Bool -> Int
f = \case {}

main :: IO ()
main = print 0
