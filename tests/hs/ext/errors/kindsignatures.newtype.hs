-- KindSignatures: a newtype's parameter written of kind * -> * is its
-- field's type, which must be of kind *. GHC 9.4.7 refuses it too.
module Main (main) where

newtype N (f :: * -> *) = N f

main :: IO ()
main = return ()
