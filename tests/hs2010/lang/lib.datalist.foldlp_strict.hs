-- rows: lib.datalist.foldl1p
-- Report 2010 20.3: foldl' and foldl1' are foldl and foldl1, strict: the same results, the accumulator reduced at
-- each step, so that a long list's sum takes no growing chain of suspensions; foldl, lazy, never looks at a value
-- that its function ignores, and foldl1' looks at each one, here the last line's undefined, which ends the program.
module Main (main) where

import Data.List (foldl', foldl1')

main :: IO ()
main = do
  print (foldl' (-) 10 [1, 2, 3 :: Int], foldl1' (-) [10, 1, 2, 3 :: Int], foldl' (flip (:)) [] "abc", foldl1' max "hello")
  print (foldl' (+) 0 [1 .. 200000 :: Integer], foldl1' (+) [1 .. 200000 :: Int])
  print (foldl (\_ x -> x) 0 [undefined, 1 :: Int], foldl1 (\_ x -> x) [undefined, 2 :: Int])
  print (foldl1' (\_ x -> x) [3, undefined, 4 :: Int])
