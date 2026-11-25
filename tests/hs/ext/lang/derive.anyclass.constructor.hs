-- DeriveAnyClass: a class of type constructors is derived at the type less its last parameter, `instance Box P`;
-- GHC 9.4.7 prints the same.
module Main (main) where

class Box f where
  label :: f a -> String
  label _ = "box"

data P a = P a deriving (Box)

main :: IO ()
main = putStrLn (label (P 'x'))
