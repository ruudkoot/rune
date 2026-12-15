-- StandaloneKindSignatures: a type has one kind signature; a second is
-- refused. GHC 9.4.7 refuses it too.
module Main (main) where

type Box :: * -> *
type Box :: * -> *
data Box a = Box a

main :: IO ()
main = return ()
