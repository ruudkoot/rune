{-# LANGUAGE Haskell2010, NoNegativeLiterals #-}
-- NegativeLiterals on by -X, off by the header, the last step: `n -1` is `n -
-- 1`.
module Main (main) where

n :: Int
n = 5

main :: IO ()
main = print (n -1)
