{-# LANGUAGE Haskell2010, ExistentialQuantification #-}
-- the constructors that Main gives type arguments, from another module
module Hidden (Box (..), Tagged (..), Phantom (..), open, openTagged, openPhantom) where

-- the `forall` binds a then b; the context and the fields name b first
data Box = forall a b. (Show b, Show a) => Box b a

-- a parameter, then the hidden types (a context on c is the roadmap's T4b)
data Tagged c = forall a b. (Show b, Show a) => Tagged c b a

-- a hidden type no field has, which a type argument still names
data Phantom = forall a b. Show b => Phantom b

open :: Box -> String
open (Box y x) = show x ++ " " ++ show y

openTagged :: Show c => Tagged c -> String
openTagged (Tagged c y x) = show c ++ " " ++ show x ++ " " ++ show y

openPhantom :: Phantom -> String
openPhantom (Phantom y) = show y
