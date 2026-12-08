-- Report 2010 10.5 and 4.4.3.1: funlhs -> pat varop pat, the left side resolved by fixity (10.6), which must leave
-- the varop being defined at the top: with infixl 9 +++, `x : xs +++ ys` resolves to x : (xs +++ ys), its top `:`.
module Main (main) where

infixl 9 +++
(+++) :: [a] -> [a] -> [a]
x : xs +++ ys = x : (xs ++ ys)
_ +++ ys = ys

main :: IO ()
main = return ()
