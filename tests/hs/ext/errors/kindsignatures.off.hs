-- Without KindSignatures a parameter of a data type is a type variable
-- alone (4.2.1). GHC 9.4.7 refuses it too.
module Main (main) where

data Box (a :: *) = Box a

main :: IO ()
main = case Box () of Box u -> print u
