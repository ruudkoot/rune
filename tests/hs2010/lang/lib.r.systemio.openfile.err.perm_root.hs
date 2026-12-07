-- rows: lib.r.systemioerror.iserror.perm
-- Report 2010 41.3.1, 42: openFile fails with isPermissionError where the user may not do what it asks: here, make a
-- file in the root directory, which is not the user's (a run as root makes it, and its jobs are skipped there).
-- Haskell 2010 has no Directory, with which 98's program takes a file's read permission away.
module Main (main) where

import System.IO
import System.IO.Error

main :: IO ()
main = do
  r <- try (openFile "/rhc-haskell2010-permission-probe" WriteMode)
  case r of
    Left e -> print (isPermissionError e, isDoesNotExistError e, isUserError e, ioeGetFileName e)
    Right h -> hClose h >> putStrLn "opened"
