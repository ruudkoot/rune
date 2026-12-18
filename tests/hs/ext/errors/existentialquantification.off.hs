-- Without ExistentialQuantification a constructor has no `forall`; GHC 9.4.7 refuses it too ("Enable
-- ExistentialQuantification or GADTs to allow this"), and rhc's hint names the switch.
module Main (main) where

data T = forall a. Show a => MkT a

main :: IO ()
main = case MkT () of MkT x -> print x
