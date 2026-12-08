-- StarIsType on by `-X`, a step that changes nothing, the feature being in
-- both editions' own sets: `*` in a kind is the kind of types.
-- GHC 9.4.7 prints the same.
module Main (main) where

newtype Twice (f :: * -> *) (a :: *) = Twice (f (f a))

main :: IO ()
main = case Twice (Just (Just 'x')) of Twice m -> print m
