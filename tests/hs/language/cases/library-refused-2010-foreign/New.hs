{-# LANGUAGE Haskell2010 #-}
-- a module of Haskell 2010 in a program of 98, whose library has no
-- `Foreign.Storable`, one of the 2010 library's modules whose units are the
-- profile's and not the snapshot's
module New (size) where
import Foreign.Storable (sizeOf)

size :: Int
size = sizeOf (0 :: Int)
