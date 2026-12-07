-- KindSignatures: a kind variable needs PolyKinds, which rhc does not read.
-- GHC 9.4.7 refuses it too.
module Main (main) where

data P (a :: k) = P

main :: IO ()
main = return ()
