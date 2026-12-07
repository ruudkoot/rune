-- Report 2010 4.5.1: a declaration group is a minimal set of mutually dependent bindings. f's signature cuts the
-- edge from xs, so xs, a simple pattern binding with no signature, is a group alone and restricts only itself
-- (4.5.5's Rule 1), and f, another group, keeps its context; in Haskell 98 they are one group, and f's signature
-- is refused.
module Main (main) where

f :: Num a => a -> a
f n = if null xs then n else n + 1

xs = [f (1 :: Int)]

main :: IO ()
main = print (f (2 :: Integer), f 2.5, xs)
