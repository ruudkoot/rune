-- StandaloneKindSignatures off: `type T :: k` is no synonym, refused with
-- D11's hint. GHC 9.4.7 refuses it too, naming StandaloneKindSignatures.
module Main (main) where

type Box :: * -> *
data Box a = Box a

main :: IO ()
main = return ()
