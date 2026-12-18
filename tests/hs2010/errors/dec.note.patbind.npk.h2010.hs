-- Report 2010 4.4.3.2: `(x + 1) = 5`, which Haskell 98's note made a pattern binding of x, is no binding in 2010:
-- (x + 1) is no pattern without n+k patterns, and no funlhs, which `( funlhs ) apat {apat}` needs an apat after.
module Main (main) where

(x + 1) = 5

main :: IO ()
main = print x
