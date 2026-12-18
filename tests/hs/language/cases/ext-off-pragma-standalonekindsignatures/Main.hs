{-# LANGUAGE Haskell2010, NoStandaloneKindSignatures #-}
-- StandaloneKindSignatures on by -X, off by the header, the last step.
module Main (main) where

type Box :: * -> *
data Box a = Box a

main :: IO ()
main = return ()
