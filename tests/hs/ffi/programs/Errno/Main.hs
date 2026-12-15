-- Foreign.C.Error on Linux (the haskell2010 roadmap's M16; the Report's 26): errno after C's own failures (chdir
-- of no directory, ENOENT), and errno set through glibc's pointer to it (EINTR, EAGAIN, EACCES) before a call that
-- sets none, so that the guards' retries are taken: resetErrno; the guards, their retries, their paths and what
-- may block; errnoToIOError's kinds; Errno's Eq, base's. Its lines are those of any Linux, and GHC 9.4.7's; its
-- `requires` keeps it to Linux, whose C has __errno_location, where tests/hs2010/lang's
-- lib.foreigncerror.geterrno_guards, the table's program, runs on any system.
import Foreign.C.Error
import Foreign.C.String (CString, withCString)
import Foreign.C.Types
import Foreign.Ptr (Ptr, nullPtr, castPtr)
import Foreign.Storable (peek, poke)
import Foreign.Marshal.Alloc (malloc, free)
import System.IO.Error

foreign import ccall unsafe "unistd.h chdir" c_chdir :: CString -> IO CInt
foreign import ccall unsafe "stdlib.h abs" c_abs :: CInt -> IO CInt
foreign import ccall unsafe "errno.h __errno_location" c_errno :: IO (Ptr CInt)

say :: [String] -> IO ()
say = putStrLn . unwords

nowhere :: FilePath
nowhere = "/nonexistent/rhc-foreign-c-error"

-- C's errno set, and a call that sets none made, so that it is the last
-- call's
setErrno :: Errno -> IO ()
setErrno (Errno n) = c_errno >>= \p -> poke p n >> c_abs 0 >> return ()

-- an action that fails with the errno the first k times it is run, the
-- count of its runs kept in the cell
failing :: Ptr CInt -> CInt -> Errno -> a -> a -> IO a
failing cell k e bad good =
  peek cell >>= \i -> poke cell (i + 1) >> if i < k then setErrno e >> return bad else return good

caught :: IO a -> IO (Either IOError a)
caught = try

kind :: IOError -> String
kind e
  | isDoesNotExistError e  = "doesNotExist"
  | isPermissionError e    = "permission"
  | isAlreadyExistsError e = "alreadyExists"
  | isAlreadyInUseError e  = "alreadyInUse"
  | isFullError e          = "full"
  | otherwise              = "other"

report :: String -> Either IOError a -> IO ()
report what r = case r of
  Left e  -> say [what, "raised", kind e, show (ioeGetFileName e)]
  Right _ -> say [what, "returned"]

main :: IO ()
main = do
  cell <- malloc :: IO (Ptr CInt)
  -- 26.1.2: getErrno after C's failure, and resetErrno
  r <- withCString nowhere c_chdir
  e <- getErrno
  say ["chdir", show r, show (e == eNOENT), show (e == eOK)]
  resetErrno
  e0 <- getErrno
  _ <- c_abs (-3)
  e1 <- getErrno
  say ["resetErrno", show (e0 == eOK), show (e1 == eOK)]
  -- isValidErrno and Eq: an invalid value equal to none, itself too
  say ["isValidErrno", show (map isValidErrno [eOK, eNOENT, Errno (-1), eBADRPC])]
  say ["Eq", show (eNOENT == eNOENT), show (eNOENT == eACCES), show (Errno (-1) == Errno (-1)),
       show (eBADRPC == eBADRPC), show (Errno 2 == eNOENT)]
  -- 26.1.3: the guards
  report "throwErrnoIfMinus1" =<< caught (throwErrnoIfMinus1 "chdir" (withCString nowhere c_chdir))
  report "throwErrnoIfMinus1_" =<< caught (throwErrnoIfMinus1_ "chdir" (withCString nowhere c_chdir))
  report "throwErrnoIf" =<< caught (throwErrnoIf (< 0) "chdir" (withCString nowhere c_chdir))
  report "throwErrnoIf_" =<< caught (throwErrnoIf_ (< 0) "chdir" (withCString nowhere c_chdir))
  report "throwErrnoIf ok" =<< caught (throwErrnoIf (< 0) "abs" (c_abs 4))
  report "throwErrnoPath" =<< caught (setErrno eACCES >> throwErrnoPath "open" "secret" :: IO ())
  report "throwErrnoPathIf" =<< caught (throwErrnoPathIf (< 0) "chdir" nowhere (withCString nowhere c_chdir))
  report "throwErrnoPathIf_" =<< caught (throwErrnoPathIf_ (< 0) "chdir" nowhere (withCString nowhere c_chdir))
  report "throwErrnoPathIfMinus1" =<< caught (throwErrnoPathIfMinus1 "chdir" nowhere (withCString nowhere c_chdir))
  report "throwErrnoPathIfMinus1_" =<< caught (throwErrnoPathIfMinus1_ "chdir" nowhere (withCString nowhere c_chdir))
  poke cell 0
  report "throwErrnoIfNull" =<< caught (throwErrnoIfNull "get" (failing cell 1 eEXIST nullPtr (castPtr cell)))
  poke cell 0
  report "throwErrnoPathIfNull" =<<
    caught (throwErrnoPathIfNull "get" "it" (failing cell 1 eBUSY nullPtr (castPtr cell)))
  -- the retries: eINTR retried, another raised
  poke cell 0
  v <- throwErrnoIfMinus1Retry "read" (failing cell 3 eINTR (-1) (7 :: Int))
  n <- peek cell
  say ["throwErrnoIfMinus1Retry", show v, show n]
  poke cell 0
  throwErrnoIfMinus1Retry_ "read" (failing cell 2 eINTR (-1) (7 :: CInt))
  n2 <- peek cell
  say ["throwErrnoIfMinus1Retry_", show n2]
  poke cell 0
  report "throwErrnoIfRetry" =<< caught (throwErrnoIfRetry (== 0) "read" (failing cell 5 eACCES 0 (1 :: Int)))
  poke cell 0
  v3 <- throwErrnoIfRetry (== 0) "read" (failing cell 2 eINTR 0 (9 :: Int))
  throwErrnoIfRetry_ (== 0) "read" (failing cell 3 eINTR 0 (9 :: Int))
  n3 <- peek cell
  say ["throwErrnoIfRetry", show v3, show n3]
  poke cell 0
  p <- throwErrnoIfNullRetry "get" (failing cell 2 eINTR nullPtr (castPtr cell))
  say ["throwErrnoIfNullRetry", show (p == castPtr cell)]
  -- may block: eAGAIN and eWOULDBLOCK run the action before the retry
  blocked <- malloc :: IO (Ptr CInt)
  poke blocked 0
  let onBlock = peek blocked >>= \b -> poke blocked (b + 1)
  poke cell 0
  v4 <- throwErrnoIfMinus1RetryMayBlock "recv" (failing cell 2 eAGAIN (-1) (11 :: Int)) onBlock
  poke cell 0
  throwErrnoIfMinus1RetryMayBlock_ "recv" (failing cell 1 eWOULDBLOCK (-1) (11 :: Int)) onBlock
  poke cell 0
  throwErrnoIfRetryMayBlock_ (< 0) "recv" (failing cell 1 eINTR (-1) (11 :: Int)) onBlock
  poke cell 0
  v5 <- throwErrnoIfRetryMayBlock (< 0) "recv" (failing cell 1 eAGAIN (-1) (12 :: Int)) onBlock
  poke cell 0
  p2 <- throwErrnoIfNullRetryMayBlock "get" (failing cell 1 eAGAIN nullPtr (castPtr cell)) onBlock
  b <- peek blocked
  say ["mayBlock", show v4, show v5, show (p2 == castPtr cell), show b]
  poke cell 0
  report "mayBlock other" =<<
    caught (throwErrnoIfMinus1RetryMayBlock "recv" (failing cell 1 eEXIST (-1) (1 :: Int)) onBlock)
  -- errnoToIOError's kinds
  let k x = kind (errnoToIOError "f" x Nothing (Just "file"))
  say ["errnoToIOError", k eNOENT, k eACCES, k eEXIST, k eBUSY, k eNOSPC,
       show (ioeGetFileName (errnoToIOError "f" eNOENT Nothing (Just "file")))]
  free blocked
  free cell
