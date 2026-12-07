-- Report 4.4.1: the declared type must be inferable for the defining occurrence, a variable of a pattern binding
-- that is not simple among them: p's binding gives it Bool -> Bool, and its signature a -> a is refused (the
-- checker accepted it until the haskell2010 roadmap's M18).
module Main (main) where

p :: a -> a
(p, q) = (not, 'x')

main :: IO ()
main = print (p True, q)
