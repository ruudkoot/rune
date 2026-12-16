-- rows: mr.rule1.constrained
-- Report 4.5.1, 4.5.5, Rule 1: f and xs, each using the other, are one declaration group, which xs, a simple
-- pattern binding with no signature, restricts; none of its constrained type variables is generalised, so f's
-- signature, with a context, is refused (the checker accepted it until the haskell2010 roadmap's M18).
module Main (main) where

f :: Num a => a -> a
f n = if null xs then n else n + 1

xs = [f (1 :: Int)]

main :: IO ()
main = print (f (2 :: Integer), f 2.5, xs)
