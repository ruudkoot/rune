-- Without DerivingVia a deriving clause has no `via`; GHC 9.4.7 refuses it too ("Illegal deriving strategy: via";
-- "Use DerivingVia to enable this extension").
module Main (main) where

newtype Age = Age Int deriving Show via Int

main :: IO ()
main = print (Age 1)
