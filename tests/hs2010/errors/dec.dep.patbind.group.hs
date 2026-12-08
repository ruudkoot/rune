-- Report 2010 4.5.1 and 4.5.2: f and g, variables of one pattern binding, are one binding, so one group, and their
-- signatures' contexts differ. rhc refuses it by 4.5.5 first, for a pattern binding that is not simple is
-- monomorphic in its constrained variables whatever its signatures say (R19), so 4.5.2's identical contexts are
-- not reached.
module Main (main) where

f :: Eq a => a -> a
g :: Ord a => a -> a
(f, g) = (id, id)

main :: IO ()
main = print (f 'x', g True)
