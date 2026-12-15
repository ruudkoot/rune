-- LexicalNegation: a `-` after no closing token and before an opening one
-- negates the atomic expression it begins, tighter than any operator:
-- `abs -y` is `abs (-y)`, `-x ^ 2` is `(-x) ^ 2`, and `-3 `mod` 5` the
-- negative literal's; every other `-` is the operator, so `(- 2)` and
-- `(- x)` are right sections; `h -1` is a negative literal's pattern; `-0.0`
-- and `-0` are negative zero at Double.
-- GHC 9.4.7 prints the same.
module Main (main) where

f :: Int -> Int
f = (- 2)

g :: Int -> Int
g y = abs -y

h :: Int -> Int
h -1 = 0
h n = n

k :: Int -> Int
k (-2) = 7
k n = n

data R = R { v :: Int }

main :: IO ()
main = do
  print (f 10, g 3, (-3) `mod` 5, -3 `mod` 5)
  print (h -1, h 4, k (-2), let z = 4 in -z :: Int)
  let x = 3 :: Int
      r = R { v = 5 }
  print (x-1, x - 1, -x ^ 2, (- x) 10, -(x + 1), -(v r))
  print (negate -0.0 :: Double, -0.0 :: Double, -0 :: Double, map (- 1) [1, 2 :: Int])
