{-# LANGUAGE Haskell2010, TypeApplications #-}
-- a type argument to a value with no signature, whose variables are
-- inferred: refused (M24)
module Main (main) where

ident x = x

main :: IO ()
main = print (ident @Int 3)
