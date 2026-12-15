-- RecordWildCards: a `..` in a pattern binding of the top level is refused
-- (tests/hs/ext/errors/recordwildcards.toplevel), and once: the uses of the
-- names it would have bound, here fields without their selectors, say
-- nothing more.
module Main (main) where

data Q = Q { u :: Int, v :: Int, w :: Int }

Q {w = third, ..} = Q 1 2 3

main :: IO ()
main = print (u + v + third)
