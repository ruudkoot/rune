-- ExistentialQuantification: a pattern binding cannot take an existential constructor apart, its hidden type
-- having no scope; GHC 9.4.7 refuses it too ("'a' is a rigid type variable bound by a pattern with
-- constructor ... in a pattern binding").
module Main (main) where

data T = forall a. Show a => MkT a

g :: T -> String
g t = let MkT x = t in show x

main :: IO ()
main = return ()
