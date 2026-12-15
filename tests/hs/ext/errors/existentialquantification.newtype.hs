-- ExistentialQuantification: a newtype's constructor cannot hide a type; GHC 9.4.7 refuses it too ("A newtype
-- constructor cannot have existential type variables").
module Main (main) where

newtype N = forall a. MkN a

main :: IO ()
main = return ()
