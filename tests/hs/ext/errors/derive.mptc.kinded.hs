-- MultiParamTypeClasses with KindSignatures: the class's last parameter is bound at a kind of two parameters, and
-- the data type, its one parameter dropped, has none left, so no instance is well-kinded; GHC 9.4.7 refuses it too
-- ("Cannot derive well-kinded instance").
module Main (main) where

class K a (f :: * -> * -> *)

data D a = D a deriving (K Int)

main :: IO ()
main = return ()
