-- KindSignatures: a type synonym's parameter written of kind * -> * takes
-- no type of kind *. GHC 9.4.7 refuses it too.
module Main (main) where

type S (f :: * -> *) = f Int

x :: S Int
x = undefined

main :: IO ()
main = return ()
