-- NoFieldSelectors leaves fields of one name in two types two definitions
-- of it, which DuplicateRecordFields allows (GHC's NFSDuplicate). GHC
-- 9.4.7 refuses it too.
module Main (main) where

data S = S { foo :: Int }
data T = T { foo :: Int }

foo :: ()
foo = ()

main :: IO ()
main = print foo
