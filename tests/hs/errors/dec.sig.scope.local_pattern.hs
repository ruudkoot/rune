-- Report 4.4.1: a local signature's type variable is its own: p's binding gives it the type of x, the enclosing
-- function's argument, and its signature a -> a is refused.
module Main (main) where

f :: b -> (b, b)
f x = (p x, q)
  where
    p :: a -> a
    (p, q) = (\y -> x, x)

main :: IO ()
main = print (f ())
