-- Without MultiWayIf, `if` takes an expression, which `|` does not begin
-- (3.6), and the refusal names the name that would allow it (D11). GHC's
-- testsuite's ParserNoMultiWayIf; GHC 9.4.7 refuses it too ("Illegal
-- multi-way if-expression").
module Main (main) where

x :: Int
x = 123

y :: Int
y = if | x < 0     -> -1
       | x == 0    -> 0
       | otherwise -> 1

main :: IO ()
main = print y
