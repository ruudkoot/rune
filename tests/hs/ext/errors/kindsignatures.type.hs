-- KindSignatures: `Type` in a kind is Data.Kind's, the kind of types by
-- another name, only where it is imported: here, a program of 98, whose
-- library has no Data.Kind, it is not in scope (2010's has it, the
-- haskell2010 roadmap's M19g; tests/hs/language/cases/kind-type*). GHC
-- 9.4.7 refuses it too, without the import.
module Main (main) where

data Box (a :: Type) = Box a

main :: IO ()
main = return ()
