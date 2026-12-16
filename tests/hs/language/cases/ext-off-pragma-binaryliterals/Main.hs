{-# LANGUAGE Haskell2010, NoBinaryLiterals #-}
-- BinaryLiterals on by -X, off by the header, the last step: `0b101` is the
-- literal `0` applied to the variable `b101`, not in scope.
module Main (main) where

main :: IO ()
main = print (0b101 :: Int)
