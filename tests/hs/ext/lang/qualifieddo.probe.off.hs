-- QualifiedDo off (D36's probe, X1's qualdo.hs): `do` is reserved, so
-- `Just.do` is no qualified name but `Just`, `.` and `do` (2.4), and `f` is
-- `Just . id` (qualifieddo.probe.on in tests/hs/ext/errors reads it as a
-- qualified `do`). GHC 9.4.7 cannot judge it: it refuses `Just.do` in every
-- mode ("Illegal qualified 'Just.do' block"), so the answer is the Report's
-- (D39).
module Main (main) where

f :: Int -> Maybe Int
f = Just.do id

main :: IO ()
main = print (f 1)
