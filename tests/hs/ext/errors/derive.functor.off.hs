module Main (main) where

-- Without DeriveFunctor, Functor is no class chapter 11 derives.
data T a = T a deriving (Functor)

main :: IO ()
main = return ()
