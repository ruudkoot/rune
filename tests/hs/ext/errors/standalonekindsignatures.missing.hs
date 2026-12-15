-- StandaloneKindSignatures: a kind signature for a type the module does
-- not declare is refused. GHC 9.4.7 refuses it too.
module Main (main) where

type Box :: * -> *

main :: IO ()
main = return ()
