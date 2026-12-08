-- Without KindSignatures a class's parameter is a type variable alone
-- (4.3.1). GHC 9.4.7 refuses it too.
module Main (main) where

class Container (f :: * -> *) where
  size :: f a -> Int

main :: IO ()
main = return ()
