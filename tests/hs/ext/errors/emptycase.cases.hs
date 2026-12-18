-- EmptyCase allows a `case` and a `\case` of no alternatives, and not a
-- `\cases`, whose alternatives say how many arguments it takes. GHC 9.4.7
-- refuses it too ("Empty list of alternatives is not allowed in \cases
-- expression").
module Main (main) where

f :: Bool -> Int
f = \cases {}

main :: IO ()
main = print 0
