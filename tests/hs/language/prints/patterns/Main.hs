{-# LANGUAGE Haskell2010, ViewPatterns, OrPatterns #-}
-- ViewPatterns' and OrPatterns' forms, printed: views in parentheses, in a
-- tuple, a list and a field, nested, and or-patterns with views and
-- literals among their alternatives.
module Main (main) where

data R = R {name :: String}

f :: Int -> (Int, [Int]) -> R -> Int
f a ((+ a) -> b, [negate -> c]) R {name = length -> n} = b + c + n
f _ ((abs -> (0; 1); 2), _) _ = 0
f _ _ _ = 1

main :: IO ()
main = print (f 1 (2, [3]) (R "four"), f 0 (1, []) (R ""))
