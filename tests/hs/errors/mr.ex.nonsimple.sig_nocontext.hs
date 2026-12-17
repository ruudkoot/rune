-- rows: R19
-- Report 4.5.5: a pattern binding that is not simple is monomorphic in its constrained variables, whatever signature
-- is given (R19): p's type variable is constrained by Num, so the signature a -> a, though it has no context, is
-- more general than the binding gives p, and is refused.
module Main (main) where

p :: a -> a
(p, q) = ((+ 1), 'x')

main :: IO ()
main = print (p 1, q)
