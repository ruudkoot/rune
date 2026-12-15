-- ExplicitNamespaces' `type` in an export list without TypeOperators: no
-- name of the list, refused as Haskell 98 refuses it, with D11's hint at
-- ExplicitNamespaces, which rhc does not support. GHC 9.4.7 refuses it too
-- (E5's P05a, under its default edition, whose TypeOperators lacks it).
module Main (main, type T) where

data T = T

main :: IO ()
main = return ()
