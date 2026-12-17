-- ExistentialQuantification: of a type a constructor hides nothing is known but its context, here none, so
-- `show` has no Show for it; GHC 9.4.7 refuses it too ("No instance for (Show a) arising from a use of 'show'").
module Main (main) where

data T = forall a. MkT a

f :: T -> String
f (MkT x) = show x

main :: IO ()
main = return ()
