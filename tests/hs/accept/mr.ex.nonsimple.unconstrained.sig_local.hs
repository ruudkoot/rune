-- Report 4.5.5: a signature that needs no constraint is allowed for a variable of a pattern binding that is not
-- simple, in a where as at the top: p is used at two types, and r with a signature less general than its binding.
module Main (main) where

f :: c -> (Char, Bool, c, Int)
f x = (p 'c', p True, q, r 3)
  where
    p :: a -> a
    (p, q) = (\y -> y, x)
    r :: Int -> Int
    (r, s) = (\y -> y, ())

main :: IO ()
main = print (f ())
