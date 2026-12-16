-- Report 2010 3.13: in a pattern guard `p <- e` the pattern and the expression have one type, unlike a
-- comprehension's generator, whose expression is a list of the pattern's type: `Just x <- [m]` is refused.
module Main (main) where

f :: Maybe Int -> Int
f m | Just x <- [m] = x
f _ = 0

main :: IO ()
main = print (f (Just 1))
