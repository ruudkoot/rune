-- PostfixOperators off (D36's probe, X1's postfix.hs): 3.5 makes a left
-- section `(e op)` the function `\y -> e op y`, a value even where `op e`
-- is bottom, so `seq` passes it; PostfixOperators reads it as `op e`
-- (postfixoperators.on).
-- GHC 9.4.7 prints the same.
module Main (main) where

op :: Int -> Int -> Int
op x = x `seq` id

main :: IO ()
main = putStrLn (((undefined :: Int) `op`) `seq` "whnf")
