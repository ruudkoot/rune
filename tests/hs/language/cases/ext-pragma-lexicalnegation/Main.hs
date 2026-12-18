{-# LANGUAGE Haskell2010, LexicalNegation #-}
-- LexicalNegation on by the header of a module of Haskell 2010: a `-` with
-- nothing closing before it and an operand after it is negation, tighter
-- than application, and any other is the operator, so `(- 2)` is a section.
module Main (main) where

main :: IO ()
main = do
  let x = 4 :: Int
  print (map (- 2) [10, 20 :: Int], negate -x, abs -x `div` 2)
