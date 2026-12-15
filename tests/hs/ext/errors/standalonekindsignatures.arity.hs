-- StandaloneKindSignatures: a data type's declaration binds all the
-- parameters its kind has, its kind then ending in `*`; one that binds
-- fewer is refused. GHC 9.4.7 refuses it too.
module Main (main) where

type Box :: * -> *
data Box = Box

main :: IO ()
main = return ()
