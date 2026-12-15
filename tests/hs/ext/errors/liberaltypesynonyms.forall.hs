-- LiberalTypeSynonyms: a `forall` heading a synonym's right-hand side, a
-- polymorphic type through a synonym, needs RankNTypes (the haskell2010
-- roadmap's M26), and is refused where it is written. GHC 9.4.7 refuses it
-- too, naming RankNTypes.
module Main (main) where

type Ident = forall a. a -> a

main :: IO ()
main = return ()
