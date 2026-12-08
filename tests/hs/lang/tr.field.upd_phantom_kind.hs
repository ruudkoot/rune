-- Report 3.15.3 and 4.6 (the haskell2010 roadmap's D46): the same at a parameter of kind * -> *, which only the
-- constructor the update cannot take has (GHC's tc190 gives it the kind by a signature): ref keeps the record's type
-- under setCount's signature, where rhc made it `()`, of kind *.
module Main (main) where

data HT ref = HT { kcount :: Int } | Ref (ref Int)

setCount :: Int -> HT s -> HT s
setCount n ht = ht { kcount = n }

main :: IO ()
main = print (kcount (setCount 7 (HT 0 :: HT Maybe)))
