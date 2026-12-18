-- PostfixOperators on (D36's probe, X1's postfix.hs): the left section
-- `(e op)` is `op e`, so `seq` forces `op undefined`, which is bottom
-- (postfixoperators.off gives 3.5's answer): the line before it printed,
-- the program ends with status 1. GHC 9.4.7 stops so too, on `undefined`.
module Main (main) where

op :: Int -> Int -> Int
op x = x `seq` id

main :: IO ()
main = do
  putStrLn "before"
  putStrLn (((undefined :: Int) `op`) `seq` "whnf")
