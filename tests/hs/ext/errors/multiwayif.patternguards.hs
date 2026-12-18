-- MultiWayIf's guards are a function's, so in 98 mode a pattern guard is
-- refused without PatternGuards (Haskell 2010's 3.13), the refusal naming
-- it (D11). rhc's own: GHC reads pattern guards in every mode.
module Main (main) where

first :: Maybe Int -> Int
first m = if | Just n <- m -> n
             | otherwise -> 0

main :: IO ()
main = print (first (Just 3))
