-- ParallelListComp: `[e | qs1 | qs2 ...]` binds each branch's variables as
-- its own comprehension does and zips the branches, the shortest ending it;
-- a branch's `let` and guards are its own.
-- GHC 9.4.7 prints the same.
module Main (main) where

main :: IO ()
main = do
  print [(x, y) | x <- "abc" | y <- [1 :: Int ..]]
  print [x + y * z | x <- [1, 2, 3] | y <- [10, 20, 30, 40] | z <- [100, 200 :: Int]]
  print [q | y <- [1 .. 10 :: Int] | z <- [30 .. 40], let q = z * z, even q]
  print [(a, b, c) | a <- [1 .. 5 :: Int], odd a | (b, c) <- zip "xyz" [True, False, True]]
  print [() | () <- [(), ()] | _ <- "abc"]
  print [[x * y | x <- [1, 2 :: Int] | y <- [n, n + 1]] | n <- [1, 2]]
