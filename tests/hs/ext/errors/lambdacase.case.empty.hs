-- LambdaCase: a `\case` with no alternatives is EmptyCase's, refused
-- without it, the refusal naming it (D11; emptycase in tests/hs/ext/lang
-- has it on). GHC 9.4.7 refuses it too under -XHaskell2010 ("Use
-- EmptyCase to allow this").
module Main (main) where

f :: Bool -> Int
f = \case {}

main :: IO ()
main = print 0
