-- RecordWildCards: a `..` in a pattern binding of the top level under a
-- pattern's signature (ScopedTypeVariables) is refused as one without it
-- is. GHC 9.4.7 accepts it, the fields without their selectors.
module Main (main) where

data Q = Q { u :: Int, v :: Int }

(Q {..} :: Q) = Q 1 2

main :: IO ()
main = print (u + v)
