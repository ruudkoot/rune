-- KindSignatures: a parameter that no field uses has the kind written, not
-- 4.6's default *, so the type is applied at that kind only. GHC 9.4.7
-- refuses it too.
module Main (main) where

data P (f :: * -> *) = P

x :: P Int
x = P

main :: IO ()
main = return ()
