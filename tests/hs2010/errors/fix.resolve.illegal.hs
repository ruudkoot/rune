-- Report 2010 10.6, case (1): operators of one precedence with different associativities are illegal together,
-- so with infixl 6 +++ and infixr 6 ***, `1 +++ 2 *** 3` is refused.
module Main (main) where

infixl 6 +++
infixr 6 ***
(+++), (***) :: Int -> Int -> Int
a +++ b = a + b
a *** b = a * b

main :: IO ()
main = print (1 +++ 2 *** 3)
