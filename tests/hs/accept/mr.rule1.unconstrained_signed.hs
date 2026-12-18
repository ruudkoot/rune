-- Report 4.5.5, Rule 1: a restricted group generalises its unconstrained variables, so f, signed with no context and
-- one group with xs, is used at two types; g, signed with a context, is a group of its own beside ys, which uses it,
-- and is overloaded.
module Main (main) where

f :: a -> a
f n = if null xs then n else n

xs = [f (1 :: Int)]

g :: Num a => a -> a
g n = n + 1

ys = [g (1 :: Int)]

main :: IO ()
main = print (f 'c', f True, xs, g 2.5, ys)
