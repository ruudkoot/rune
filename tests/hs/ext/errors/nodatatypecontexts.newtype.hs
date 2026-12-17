-- NoDatatypeContexts: a context on `newtype` refused too.
-- GHC 9.4.7 refuses it too.
module Main (main) where

newtype Ord a => Box a = Box a

main :: IO ()
main = case Box 'q' of Box c -> print c
