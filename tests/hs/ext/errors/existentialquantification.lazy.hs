-- ExistentialQuantification: a lazy pattern cannot take an existential constructor apart, its hidden type having
-- no scope; GHC 9.4.7 refuses it too ("An existential or GADT data constructor cannot be used inside a lazy (~)
-- pattern").
module Main (main) where

data T = forall a. Show a => MkT a

f :: T -> String
f ~(MkT x) = show x

main :: IO ()
main = putStrLn (f (MkT 'x'))
