{-# LANGUAGE KindSignatures #-}
-- `Type` without Data.Kind's import is not in scope, as GHC 9.4.7 has it.
module Main (main) where

data Box (a :: Type) = Box a

main :: IO ()
main = return ()
