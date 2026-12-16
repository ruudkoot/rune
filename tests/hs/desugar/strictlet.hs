{-# LANGUAGE Haskell2010, BangPatterns #-}
-- BangPatterns' strict bindings (GHC's strict.rst, SPLIT-STRICT): `let !x =
-- e` evaluates x before the body, and `let !p = e` matches p before it,
-- what p binds staying lazy; a strict binding of no variable is matched all
-- the same, one the checker generalises is evaluated, and one of a
-- recursive group once the group is bound; and a pattern guard's bang. The
-- last binding fails to match, though nothing uses its variable. GHC 9.4.7
-- prints the same and ends the same.
module Main (main) where

double :: Int -> Int
double y = w
  where !w = y * 2

-- a pattern guard's bang
guarded :: Int -> Int
guarded x | !y <- x + 1, y > 3 = y
          | otherwise = 0

main :: IO ()
main = do
  let !(xs, ys) = ([], [])
  print (length (xs :: [Int]), length (ys :: [Bool]), length (xs :: [Bool]))
  let !_ = length [1, 2, 3 :: Int]
      !(True, n) = (True, 4 :: Int)
  print n
  let !ones = 1 : ones
  print (take 3 (ones :: [Int]))
  let !(a, _) = (5 :: Int, undefined :: Int)
      !f = \x -> x + a
  print (f 1, double 7, guarded 3, guarded 4)
  let !(Just z) = (Nothing :: Maybe Int)
  print (0 :: Int)
