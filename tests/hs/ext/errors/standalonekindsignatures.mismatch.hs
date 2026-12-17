-- StandaloneKindSignatures with KindSignatures: a parameter's written
-- kind is the signature's, and one of another kind is refused. GHC 9.4.7
-- refuses it too.
module Main (main) where

type Box :: * -> *
data Box (f :: * -> *) = Box

main :: IO ()
main = return ()
