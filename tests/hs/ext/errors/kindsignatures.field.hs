-- KindSignatures: a parameter written of kind * is applied in a field as one
-- of kind * -> * would be. GHC 9.4.7 refuses it too.
module Main (main) where

data Box (f :: *) = Box (f Int)

main :: IO ()
main = return ()
