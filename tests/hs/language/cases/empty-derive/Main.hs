-- Haskell 2010's chapter 11, condition 6: a type with no constructors derives nothing
module Main where
data Void deriving Show
main :: IO ()
main = return ()
