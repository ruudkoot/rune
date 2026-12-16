-- GHC's testsuite, typecheck/should_compile/tc151 (rankntypes.tc151 of
-- tests/hs/ext/accept, which is only checked), with a main that maps two
-- sequences with mapSequ and lists them, so that it is compiled and run
-- (the mid-proposals roadmap's M1: rank-3 types, held lazily, and a value
-- whose type is the same as the one wanted up to the names of its
-- foralls' variables). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

-- A test for rank-3 types

module Main (main) where

data Fork a                   =  ForkC a a

mapFork                       :: forall a1 a2 . (a1 -> a2) -> (Fork a1 -> Fork a2)
mapFork mapA (ForkC a1 a2)    =  ForkC (mapA a1) (mapA a2)

data SequF s a    =  EmptyF | ZeroF (s (Fork a)) | OneF a (s (Fork a))
newtype HFix h a  =  HIn (h (HFix h) a)

type Sequ =  HFix SequF

mapSequF  :: forall s1 s2 . (forall b1 b2 . (b1 -> b2) -> (s1 b1 -> s2 b2))
                         -> (forall a1 a2 . (a1 -> a2) -> (SequF s1 a1 -> SequF s2 a2))
mapSequF mapS mapA EmptyF     =  EmptyF
mapSequF mapS mapA (ZeroF as) =  ZeroF (mapS (mapFork mapA) as)
mapSequF mapS mapA (OneF a as)=  OneF (mapA a) (mapS (mapFork mapA) as)

mapHFix :: forall h1 h2 . (forall f1 f2 . (forall c1 c2 . (c1 -> c2) -> (f1 c1 -> f2 c2))
                                          -> (forall b1 b2 . (b1 -> b2) -> (h1 f1 b1 -> h2 f2 b2)))
                          -> (forall a1 a2 . (a1 -> a2) -> (HFix h1 a1 -> HFix h2 a2))
mapHFix mapH mapA (HIn v)     =  HIn (mapH (mapHFix mapH) mapA v)

mapSequ  :: forall a1 a2 . (a1 -> a2) -> (Sequ a1 -> Sequ a2)
mapSequ  =  mapHFix mapSequF

toList :: Sequ a -> [a]
toList (HIn EmptyF) = []
toList (HIn (ZeroF s)) = concatMap forks (toList s)
toList (HIn (OneF a s)) = a : concatMap forks (toList s)

forks :: Fork a -> [a]
forks (ForkC a b) = [a, b]

main :: IO ()
main = do
  let s = HIn (OneF 1 (HIn (OneF (ForkC 2 3) (HIn EmptyF)))) :: Sequ Int
      z = HIn (ZeroF (HIn (OneF (ForkC 4 5) (HIn EmptyF)))) :: Sequ Int
  print (toList (mapSequ (* 10) s))
  print (toList (mapSequ show z))
