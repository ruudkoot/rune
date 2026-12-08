-- Report 2010 3.13: a guard's bindings are in scope in the qualifiers after it and the body, and not in those
-- before it: `x > 0` precedes the `Just x` that would bind it.
module Main (main) where

f :: Maybe Int -> Int
f m | x > 0, Just x <- m = x
f _ = 0

main :: IO ()
main = print (f (Just 1))
