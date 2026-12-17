-- LexicalNegation: a `-` before a space is the operator, never a negation,
-- so `- 5` with no operand on its left does not parse.
-- GHC 9.4.7 refuses it too, "parse error on input '-'".
module Main (main) where

x :: Int
x = - 5

main :: IO ()
main = print x
