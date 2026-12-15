-- LexicalNegation on (D36's probe, X1's lexneg.hs): `(- 2)`, its `-` before
-- a space, is the right section of subtraction, a function where an Int is
-- wanted, where 3.5 makes it the negation of 2 (lexicalnegation.off in
-- tests/hs/ext/lang).
-- GHC 9.4.7 refuses it too.
module Main (main) where

f :: Int
f = (- 2)

main :: IO ()
main = print f
