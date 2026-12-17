module Main (main) where

-- DeriveFunctor: the last parameter as an argument of a type but its last; GHC 9.4.7 refuses it too.
data G a = G (Either a Int) deriving (Functor)

main :: IO ()
main = return ()
