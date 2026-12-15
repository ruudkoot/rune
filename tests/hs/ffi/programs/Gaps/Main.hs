-- E10's item 4 (results/E10/progs/Gaps.hs), for Haskell 2010: probes of Foreign.*'s requirements against Rune's model,
-- and, since M16 made a Ptr a raw address (D29), its pointer cases as addresses: order, difference, alignment, a
-- pointer peeked from memory (environ, C's array of the environment's strings), a peek past an allocation's end read
-- as C reads it, and no identity a pointer C returns.
module Main (main) where

import Foreign.Ptr
import Foreign.Storable
import Foreign.C.Types (CInt(..), CChar(..), CSize(..))
import Foreign.C.String (CString, newCString, peekCString)
import System.IO.Error (catch)
import FfiProbe (liveResources)
import System.IO (hFlush, stdout)

type Cmp = Ptr CInt -> Ptr CInt -> IO CInt
foreign import ccall "wrapper" mkCmp :: Cmp -> IO (FunPtr Cmp)
foreign import ccall "dynamic" callCmp :: FunPtr Cmp -> Cmp
foreign import ccall "getenv" c_getenv :: CString -> IO (Ptr CChar)
foreign import ccall "strchr" c_strchr :: CString -> CInt -> IO CString
foreign import ccall "strlen" c_strlen :: CString -> IO CSize
foreign import ccall "&optind" p_optind :: Ptr CInt
foreign import ccall "&errno" p_errno :: Ptr CInt
foreign import ccall "malloc" c_malloc :: CSize -> IO (Ptr CInt)
foreign import ccall "free" c_free :: Ptr CInt -> IO ()
foreign import ccall "&free" p_free :: FunPtr (Ptr CInt -> IO ())
foreign import ccall "dynamic" callFree :: FunPtr (Ptr CInt -> IO ()) -> Ptr CInt -> IO ()
foreign import ccall "atexit" c_atexit :: FunPtr (IO ()) -> IO CInt
foreign import ccall "wrapper" mkAction :: IO () -> IO (FunPtr (IO ()))
foreign import ccall "close" c_close :: CInt -> IO CInt
foreign import ccall "&environ" p_environ :: Ptr (Ptr CString)

probe :: String -> IO () -> IO ()
probe what act = do
  putStr (what ++ ": ")
  hFlush stdout
  act `catch` \e -> putStrLn ("IOError: " ++ show e)
  hFlush stdout

main :: IO ()
main = do
  n0 <- liveResources
  probe "a dynamic call of a wrapper's FunPtr" $ do
    cmp <- mkCmp (\_ _ -> return 0)
    r <- callCmp cmp nullPtr nullPtr
    print r
  probe "a dynamic call of an & import's FunPtr (free)" $ do
    p <- c_malloc 8
    callFree p_free p
    putStrLn "ok"
  probe "peek at an & import of data (optind)" $ do
    v <- peek p_optind
    print v
  probe "an & import of errno (a macro in glibc)" $ do
    v <- peek p_errno
    print v
  name <- newCString "HOME"
  probe "getenv twice: == on addresses" $ do
    p <- c_getenv name
    q <- c_getenv name
    print (p == q)
  probe "peekCString of a pointer C returned (no known extent)" $ do
    p <- c_getenv name
    s <- peekCString p
    putStrLn (show (length s > 0))
  hello <- newCString "hello world"
  probe "strchr into our allocation, then peekCString" $ do
    p <- c_strchr hello 119
    peekCString p >>= putStrLn
  probe "plusPtr into our allocation, passed to C" $ do
    n <- c_strlen (plusPtr hello 6)
    print n
  probe "plusPtr into our allocation, peeked by Haskell" $ do
    s <- peekCString (plusPtr hello 6)
    putStrLn s
  probe "plusPtr past the end of our allocation" $ do
    let p = plusPtr hello 64 :: Ptr CChar
    p `seq` putStrLn "made"
  probe "order and difference of addresses" $ do
    let p = plusPtr hello 6 :: Ptr CChar
    print (compare hello p, compare p hello, nullPtr < hello, p `minusPtr` hello, hello `minusPtr` p)
  probe "alignment of malloc's block and past it" $ do
    print (alignPtr hello 8 == hello, alignPtr (plusPtr hello 1) 8 `minusPtr` hello, alignPtr (plusPtr hello 8) 8 `minusPtr` hello)
  probe "a pointer peeked from memory (environ)" $ do
    env <- peek p_environ
    s <- peek env >>= peekCString
    print (env /= nullPtr, '=' `elem` s)
  probe "a C malloc'd block peeked and poked (no extent known)" $ do
    p <- c_malloc 16
    pokeElemOff p 3 77
    v <- peekElemOff p 3
    c_free p
    print v
  probe "live identities after 1000 getenv calls (none: an address is no identity)" $ do
    m0 <- liveResources
    mapM_ (\_ -> c_getenv name) [1 .. 1000 :: Int]
    m1 <- liveResources
    print (m1 - m0)
  probe "a wrapper given to atexit, run after main" $ do
    act <- mkAction (putStrLn "WRONG? the atexit callback ran")
    r <- c_atexit act
    print r
  n1 <- liveResources
  putStrLn ("live identities at the end: " ++ show n0 ++ " -> " ++ show n1)
