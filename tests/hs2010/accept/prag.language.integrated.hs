-- Report 2010 12.3: the names of the extensions Haskell 2010 integrated, which implementations are encouraged to
-- support, each supported: pattern guards, n+k patterns off, relaxed polymorphic recursion, a type with no
-- constructors, and `foreign` a keyword.
{-# LANGUAGE PatternGuards, NoNPlusKPatterns, RelaxedPolyRec, EmptyDataDecls, ForeignFunctionInterface #-}
module Main (main) where

data Void

f :: Eq a => a -> Bool
f x = x == x || g True

g :: Ord a => a -> Bool
g y = y < y || f y

-- under NoNPlusKPatterns, `n + 1` on the left is a definition of (+)
plus :: Int
plus = let { n + 1 = n * 10 } in 5 + 1

main :: IO ()
main = print (f 'c', g (1 :: Int), plus, case Just (5 :: Int) of { m | Just n <- m -> n; _ -> 0 })
