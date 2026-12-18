-- A view's expression names a variable an argument to its right binds,
-- which is not in its scope: only those to its left are
-- (view_patterns.rst).
-- GHC 9.4.7 refuses it too: "Variable not in scope: g".
module Main (main) where

f :: (Int -> Int) -> Int -> Int
f (g -> x) g = x

main :: IO ()
main = print (f id 1)
