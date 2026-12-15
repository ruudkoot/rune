{-# LANGUAGE Haskell2010, NoStrictData #-}
-- StrictData on by -X, off by the header, the last step.
module Main (main) where

data T = T ~Int

main :: IO ()
main = case T 1 of T n -> print n
