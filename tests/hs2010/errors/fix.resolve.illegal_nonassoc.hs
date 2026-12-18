-- Report 2010 10.6, case (1): two non-associative operators of one precedence are illegal together, the same
-- operator or two: with infix 4 =.=, `a =.= b == c` is refused.
module Main (main) where

infix 4 =.=
(=.=) :: Int -> Int -> Bool
a =.= b = a == b

main :: IO ()
main = print (1 =.= 1 == True)
