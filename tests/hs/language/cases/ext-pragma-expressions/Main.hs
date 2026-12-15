{-# LANGUAGE Haskell2010, EmptyCase, EmptyDataDecls, MultiWayIf, QualifiedDo #-}
-- M19e's names on by a header of Haskell 2010: a `case` of no
-- alternatives, a multi-way `if` with a pattern guard, and `M.do` of the
-- Prelude by its qualifier.
module Main (main) where

import qualified Prelude as P
import Prelude

data Void

absurd :: Void -> a
absurd v = case v of {}

classify :: Maybe Int -> String
classify m = if | Just n <- m, n > 0 -> "positive"
                | Just _ <- m -> "other"
                | otherwise -> "none"

main :: IO ()
main = do
  print (map classify [Just 3, Just 0, Nothing])
  print (P.do { x <- [1, 2 :: Int]; [x, 10 * x] })
  print (length [absurd undefined :: Int])
