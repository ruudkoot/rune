-- KindSignatures: Data.Kind's `Type`, the kind of types by another name,
-- is in neither library, so a kind is written with `*`. GHC 9.4.7 refuses
-- it too, without the import.
module Main (main) where

data Box (a :: Type) = Box a

main :: IO ()
main = return ()
