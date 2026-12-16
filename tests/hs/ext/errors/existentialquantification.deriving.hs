-- ExistentialQuantification: no instance is derived for a type with a constructor that hides types; GHC 9.4.7
-- refuses it too ("Constructor 'MkT' has existential type variables").
module Main (main) where

data T = forall a. Show a => MkT a deriving Show

main :: IO ()
main = return ()
