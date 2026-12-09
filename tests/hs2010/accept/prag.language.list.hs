-- Report 2010 12.3: {-# LANGUAGE F1, ..., Fn #-} names a comma-separated list of language features, each in force:
-- pattern guards, a type with no constructors, and a group of two signed bindings of unequal contexts.
{-# LANGUAGE PatternGuards, EmptyDataDecls, RelaxedPolyRec #-}
module Main (main) where

data Void

f :: Eq a => a -> Bool
f x = x == x || g True

g :: Ord a => a -> Bool
g y = y < y || f y

main :: IO ()
main = print (f 'c', g (1 :: Int), case Just (3 :: Int) of { m | Just n <- m -> n; _ -> 0 })
