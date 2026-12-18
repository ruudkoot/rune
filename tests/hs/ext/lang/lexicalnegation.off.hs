-- LexicalNegation off (D36's probe, X1's lexneg.hs): `(- 2)` is the
-- negation of 2 in parentheses (3.5: no section of `-`), -2;
-- LexicalNegation reads it as the right section of subtraction, a function
-- where an Int is wanted (lexicalnegation.on in tests/hs/ext/errors).
-- GHC 9.4.7 prints the same.
module Main (main) where

f :: Int
f = (- 2)

main :: IO ()
main = print f
