-- Report 3.15.3 (the haskell2010 roadmap's D46): an update is of the record's type with each parameter that only
-- updated fields have free, so one that no field has is as the context makes it: HT's ref kept under setCount's
-- signature (GHC 9.4.7 prints 7) and changed under relabel's; P's a kept and its b changed, the field without b
-- updated first; an update with no signature, of type HT a -> HT b; one bound by a let and used at two types; and
-- one whose field is selected at once, its ref free.
module Main (main) where

data HT ref = HT { kcount :: Int }

setCount :: Int -> HT s -> HT s
setCount n ht = ht { kcount = n }

relabel :: HT s -> HT t
relabel ht = ht { kcount = kcount ht * 2 }

data P a b = P { pa :: Int, pb :: b }

retag :: P a Int -> P a Char
retag p = p { pa = 1, pb = 'x' }

bump ht = ht { kcount = kcount ht + 1 }

twice :: HT s -> (HT Bool, HT Char)
twice ht = let y = ht { kcount = 3 } in (y, y)

peek :: HT s -> Int
peek ht = kcount (ht { kcount = 5 })

main :: IO ()
main = do
  print (kcount (setCount 7 (HT 0 :: HT Int)))
  print (kcount (relabel (HT 21 :: HT Bool) :: HT [Int]))
  print (case retag (P 0 5 :: P Bool Int) of P n c -> (n, c))
  print (kcount (bump (HT 41 :: HT [Bool])))
  print (case twice (HT 0 :: HT ()) of (a, b) -> kcount a + kcount b)
  print (peek (HT 0 :: HT Bool))
  print (kcount ((HT 0 :: HT Int) { kcount = 9 }))
