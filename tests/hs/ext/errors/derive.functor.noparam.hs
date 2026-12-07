module Main (main) where

-- DeriveFunctor: Functor of a type of no parameter; GHC 9.4.7 refuses it too.
data U = U deriving (Functor)

main :: IO ()
main = return ()
