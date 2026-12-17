{-# LANGUAGE Haskell2010, ViewPatterns, OrPatterns #-}
-- ViewPatterns and OrPatterns on by the header: or-patterns of views, an
-- argument's view naming the argument before it, and a view of an
-- or-pattern (GHC 9.12's or_patterns.rst, its examples).
module Main (main) where

f :: Int -> Int -> Bool
f a ((== a) -> True; (> 10) -> True) = True
f _ _ = False

small :: Int -> Bool
small (abs -> (0; 1; 2); 3) = True
small _ = False

main :: IO ()
main = do
  print (f 1 1, f 1 11, f 1 2)
  print (map small [-2, 3, -3, 4])
