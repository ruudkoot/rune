-- KindSignatures: a class's parameter written of kind * is applied in a
-- method's signature. GHC 9.4.7 refuses it too.
module Main (main) where

class C (f :: *) where
  m :: f a

main :: IO ()
main = return ()
