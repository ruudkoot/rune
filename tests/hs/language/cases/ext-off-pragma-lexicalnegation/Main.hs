{-# LANGUAGE Haskell2010, NoLexicalNegation #-}
-- LexicalNegation on by -X, off by the header, the last step: `(- 2)` is the
-- negation of 2, not a section.
module Main (main) where

main :: IO ()
main = print ((- 2) :: Int)
