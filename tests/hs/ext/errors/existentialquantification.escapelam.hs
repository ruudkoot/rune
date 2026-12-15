-- ExistentialQuantification: a lambda gives out the type its pattern's constructor hides; GHC 9.4.7 refuses it
-- too ("'a' is a rigid type variable bound by a pattern with constructor").
module Main (main) where

data T = forall a. MkT a (a -> Int)

h = \(MkT x _) -> x

main :: IO ()
main = return ()
