-- Report 2010 4.4.3.1: fixity resolution applies to the left side of an infix function binding and must leave the
-- varop being defined at the top: with infix 6 ##, `a ## b : xs = exp` resolves to (a ## b) : xs, a pattern
-- binding whose (a ## b) is no pattern, so it is refused (the Report's example).
module Main (main) where

infix 6 ##
(##) :: Int -> [Int] -> [Int]
a ## b : xs = xs
_ ## xs = xs

main :: IO ()
main = print (1 ## [2, 3])
