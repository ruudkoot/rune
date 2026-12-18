-- 8.5.1: an `&` import has the type Ptr a or FunPtr a, not StablePtr a, though 8.4.2 makes a StablePtr a basic
-- foreign type passed as a pointer (the haskell2010 roadmap's M16), nor a newtype of one.
module Main (main) where

import Foreign.Ptr (Ptr)
import Foreign.StablePtr (StablePtr)

newtype Held = Held (StablePtr Int)

foreign import ccall "&environ" ok :: Ptr (Ptr ())
foreign import ccall "&environ" bad1 :: StablePtr Int
foreign import ccall "&environ" bad2 :: Held

main :: IO ()
main = ok `seq` bad1 `seq` bad2 `seq` return ()
