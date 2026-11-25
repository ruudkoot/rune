module Main (main) where

-- DeriveFunctor: the last parameter as a function's argument, where fmap cannot reach it; GHC 9.4.7 refuses it too.
data F a = F (a -> Int) deriving (Functor)

main :: IO ()
main = return ()
