-- Data.Ix at a 15-tuple (the haskell2010 roadmap's M13; 19.2, N16): the instances go to tuples of 15, where 19's list
-- stops at 5 (T10:12553, 12562). range, index, inRange and rangeSize of a 15-tuple, and an array indexed by one.
module Main (main) where

import Data.Array
import Data.Ix

type T15 = (Int, Int, Int, Int, Int, Int, Int, Int, Int, Int, Int, Int, Int, Int, Bool)

lo, hi, mid :: T15
lo  = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, False)
hi  = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, True)
mid = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, False)

main :: IO ()
main = do
  print (rangeSize (lo, hi), index (lo, hi) mid, inRange (lo, hi) mid, inRange (lo, mid) hi)
  print (map index15 (range (lo, hi)))
  let a = listArray (lo, hi) "abcd"
  print (a ! mid, bounds a == (lo, hi))
  where
    index15 (_, _, _, _, _, _, _, _, _, _, _, _, _, n, b) = (n, b)
