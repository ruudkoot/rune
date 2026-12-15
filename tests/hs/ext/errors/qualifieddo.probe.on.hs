-- QualifiedDo on (D36's probe, X1's qualdo.hs): `Just.do id` is a `do`
-- block of the one statement `id`, which is the block, so `f` is `id`, of
-- the wrong type (qualifieddo.probe.off in tests/hs/ext/lang gives the
-- Report's answer). GHC 9.4.7 refuses it so too ("Couldn't match type
-- 'Int' with 'Maybe Int'").
module Main (main) where

f :: Int -> Maybe Int
f = Just.do id

main :: IO ()
main = print (f 1)
