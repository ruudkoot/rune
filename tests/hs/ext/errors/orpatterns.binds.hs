-- An or-pattern's alternatives bind no variable (GHC 9.12's
-- or_patterns.rst, its example; GHC 9.4.7 has no OrPatterns).
module Main (main) where

value :: Either a a -> a
value (Left x; Right x) = x

main :: IO ()
main = print (value (Left 'a' :: Either Char Char))
