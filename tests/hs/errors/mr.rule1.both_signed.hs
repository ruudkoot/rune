-- rows: mr.rule1.group mr.rule1.constrained
-- Report 4.5.5: Rule 1 applies to nested definitions as at the top: in a where, f, signed with a context, and xs,
-- unsigned, are one restricted group, and f's signature is refused.
module Main (main) where

main :: IO ()
main = print (h ())
  where
    h () = (f (2 :: Integer), f 2.5, xs)
    f :: Num a => a -> a
    f n = if null xs then n else n + 1
    xs = [f (1 :: Int)]
