-- LambdaCase on (D36's probe, X1's lcases.hs): `\cases` is a lambda that
-- matches, here with one alternative of no pattern, so the `cases` of its
-- body is a variable no one binds (lambdacase.cases.off in tests/hs/ext/lang
-- gives Haskell 2010's answer). GHC 9.4.7 refuses it so too.
module Main (main) where

f :: Int -> Int
f = \cases -> cases + 1

main :: IO ()
main = print (f 1)
