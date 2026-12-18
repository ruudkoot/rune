-- Module Foreign.Marshal.Utils, chapter 34 of the Haskell 2010 Report,
-- which prints no code for it: base 4.3's, over Foreign.Marshal.Alloc and
-- C's memcpy and memmove (the haskell2010 roadmap's M16), as
-- provenance.tsv says. A modified version of the Report and of base, which
-- does not define Haskell 2010: LICENSE says what was changed.
--
-- A size is passed C as a CSize, size_t on the target of the profile
-- --ffi-profile names (Foreign.C.Types, M16b), as base and
-- Foreign.Marshal.Alloc pass it.

module Foreign.Marshal.Utils (
    with, new, fromBool, toBool, maybeNew, maybeWith, maybePeek,
    withMany, copyBytes, moveBytes
  ) where

import Foreign.C.Types (CSize(..))
import Foreign.Ptr (Ptr, nullPtr)
import Foreign.Storable (Storable(poke))
import Foreign.Marshal.Alloc (malloc, alloca)

-- ---- 34.1.1, combined allocation and marshalling ----

new     :: Storable a => a -> IO (Ptr a)
new val  =
  do
    ptr <- malloc
    poke ptr val
    return ptr

-- the block freed when f returns or raises
with       :: Storable a => a -> (Ptr a -> IO b) -> IO b
with val f  =
  alloca $ \ptr -> do
    poke ptr val
    res <- f ptr
    return res

-- ---- 34.1.2, Bool's values (not 0 is True) ----

fromBool       :: Num a => Bool -> a
fromBool False  = 0
fromBool True   = 1

toBool :: Num a => a -> Bool
toBool  = (/= 0)

-- ---- 34.1.3, Maybe's values (nullPtr is Nothing) ----

maybeNew :: (      a -> IO (Ptr a))
         -> (Maybe a -> IO (Ptr a))
maybeNew  = maybe (return nullPtr)

maybeWith :: (      a -> (Ptr b -> IO c) -> IO c)
          -> (Maybe a -> (Ptr b -> IO c) -> IO c)
maybeWith  = maybe ($ nullPtr)

maybePeek                           :: (Ptr a -> IO b) -> Ptr a -> IO (Maybe b)
maybePeek peek ptr | ptr == nullPtr  = return Nothing
                   | otherwise       = do a <- peek ptr; return (Just a)

-- ---- 34.1.4, lists of storable values ----

withMany :: (a -> (b -> res) -> res)  -- a with combinator for one value
         -> [a]                       -- the values
         -> ([b] -> res)              -- the action on the list of them marshalled
         -> res
withMany _       []     f = f []
withMany withFoo (x:xs) f = withFoo x $ \x' ->
                              withMany withFoo xs (\xs' -> f (x':xs'))

-- ---- 34.1.5, C's memcpy and memmove (destination, then source) ----

-- the areas may not overlap
copyBytes               :: Ptr a -> Ptr a -> Int -> IO ()
copyBytes dest src size  = do _ <- memcpy dest src (fromIntegral size)
                              return ()

-- the areas may overlap
moveBytes               :: Ptr a -> Ptr a -> Int -> IO ()
moveBytes dest src size  = do _ <- memmove dest src (fromIntegral size)
                              return ()

foreign import ccall unsafe "string.h memcpy"  memcpy  :: Ptr a -> Ptr a -> CSize -> IO (Ptr a)
foreign import ccall unsafe "string.h memmove" memmove :: Ptr a -> Ptr a -> CSize -> IO (Ptr a)
