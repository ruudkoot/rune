{-# LANGUAGE Haskell2010, MultiParamTypeClasses, GeneralizedNewtypeDeriving, DerivingVia, DerivingStrategies,
             DeriveAnyClass #-}
-- The haskell2010 roadmap's M21b with M22: deriving classes of several
-- parameters, a clause giving the class its types before the data type:
-- GND's `C [a]` with a variable of the clause's own, DerivingVia's
-- `Convert Bool` via Int, each dictionary the representation's at the
-- same types, cast whole (D37), and DeriveAnyClass's `Describe Bool`,
-- its context its superclass's at the head, found by the fixpoint
module Main (main) where

class C a b where
  op :: a -> b -> b

instance C [a] Char where
  op _ x = x

newtype T = T Char deriving newtype (C [a])

class Convert a b where
  convert :: a -> b

instance Convert Bool Int where
  convert b = if b then 1 else 0

newtype Age = Age Int
  deriving (Convert Bool) via Int

class Show b => Describe a b where
  describe :: a -> b -> String
  describe _ b = show b

data Wrap a = Wrap a deriving (Show, Describe Bool)

main :: IO ()
main = case (op "x" (T 'y'), convert True :: Age) of
         (T c, Age n) -> putStrLn (c : show n ++ describe True (Wrap 'w'))
