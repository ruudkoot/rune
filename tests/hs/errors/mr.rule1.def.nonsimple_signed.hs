-- rows: mr.rule1.group mr.rule1.constrained
-- Report 4.5.5, Rule 1: a group holding a pattern binding that is not simple is restricted: f, signed with a
-- context, and (ys, zs) are one group, and f's signature is refused.
module Main (main) where

f :: Num a => a -> a
f n = if null ys then n else n + 1

(ys, zs) = ([f (1 :: Int)], 'z')

main :: IO ()
main = print (f 2.5, ys, zs)
