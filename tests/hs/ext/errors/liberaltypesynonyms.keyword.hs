-- LiberalTypeSynonyms implies ExplicitForAll, which makes `forall` a
-- keyword of types: a type variable of that name, a valid program of
-- Haskell 98, is refused (D36). GHC 9.4.7 refuses it too.
module Main (main) where

ident :: forall -> forall
ident x = x

main :: IO ()
main = print (ident 'f')
