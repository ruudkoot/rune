-- rows: lib.r.systemioerror.iserror.inuse lib.r.systemioerror.iserror.eof lib.r.systemioerror.iserror.illegal lib.r.systemioerror.iserror.user lib.r.systemio.iserror.bool lib.r.systemioerror.ioegethandle lib.r.systemioerror.ioegetfilename lib.r.systemioerror.ioegeterrorstring.user lib.r.systemioerror.try lib.r.systemio.openfile.err.notexist lib.r.systemio.openfile.err.inuse lib.r.systemio.lock.writer
-- Report 2010 41.3.1, 41.3.4, 42: each error's predicates (exists, does-not-exist, in-use, full, EOF, illegal, permission,
-- user), each true of its own kind only; ioeGetFileName and ioeGetHandle of the error that refers to a file or a
-- handle, ioeGetErrorString of a user error its string; try's Left and Right; a file open for output cannot be
-- opened again.
-- Haskell 2010 has no Directory, whose createDirectory 98's program fails with an existing directory, and no other
-- operation of its library that fails so: isAlreadyExistsError is seen false of each other kind (the error made by
-- mkIOError, M14's, is left to its rows).
module Main (main) where

import System.IO
import System.IO.Error

kinds :: IOError -> [Bool]
kinds e = map ($ e) [isAlreadyExistsError, isDoesNotExistError, isAlreadyInUseError, isFullError, isEOFError,
                     isIllegalOperation, isPermissionError, isUserError]

caught :: String -> IO a -> IO (Maybe IOError)
caught what act = do
  r <- try act
  case r of
    Left e -> putStrLn (what ++ ": " ++ show (kinds e)) >> return (Just e)
    Right _ -> putStrLn (what ++ ": no error") >> return Nothing

main :: IO ()
main = do
  Just e1 <- caught "openFile of a missing file" (openFile "missing.txt" ReadMode)
  print (ioeGetFileName e1, fmap (const ()) (ioeGetHandle e1))
  w <- openFile "inuse.txt" WriteMode
  _ <- caught "openFile for writing of a file open for writing" (openFile "inuse.txt" WriteMode)
  _ <- caught "openFile for reading of a file open for writing" (openFile "inuse.txt" ReadMode)
  hClose w
  writeFile "eof.txt" ""
  h <- openFile "eof.txt" ReadMode
  Just e2 <- caught "hGetChar at end of file" (hGetChar h)
  print (fmap (== h) (ioeGetHandle e2), ioeGetFileName e2 == Nothing || ioeGetFileName e2 == Just "eof.txt")
  hClose h
  _ <- caught "hPutStr on a closed handle" (hPutStr h "x")
  Just e3 <- caught "fail" (fail "the user's own" :: IO ())
  Just e4 <- caught "ioError (userError s)" (ioError (userError "another"))
  print (ioeGetErrorString e3, ioeGetErrorString e4, fmap (const ()) (ioeGetHandle e3), ioeGetFileName e4)
  r <- try (return 'r')
  print (either (const "Left") (: []) r)
