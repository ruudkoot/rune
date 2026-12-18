{-# LANGUAGE Haskell2010, TypeApplications #-}
-- a type argument to a value whose type has no variable: refused, and
-- such a value's interface is not marked, so that a module's interface
-- keeps its bytes when only its edition changes (M24)
module Main (main) where

twice :: Int -> Int
twice n = n * 2

main :: IO ()
main = print (twice @Int 3)
