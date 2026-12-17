-- rows: lib.r.systemioerror.iserror.exists lib.systemioerror.export.ioerrortype lib.systemioerror.annotateioerror lib.systemioerror.export.annotateioerror lib.systemioerror.export.mkioerror lib.systemioerror.alreadyexistserrortype lib.systemioerror.alreadyinuseerrortype lib.systemioerror.data.ioerrortype lib.systemioerror.doesnotexisterrortype lib.systemioerror.eoferrortype lib.systemioerror.export.alreadyexistserrortype lib.systemioerror.export.alreadyinuseerrortype lib.systemioerror.export.doesnotexisterrortype lib.systemioerror.export.eoferrortype lib.systemioerror.export.fullerrortype lib.systemioerror.export.illegaloperationerrortype lib.systemioerror.export.permissionerrortype lib.systemioerror.export.usererrortype lib.systemioerror.fullerrortype lib.systemioerror.illegaloperationerrortype lib.systemioerror.inst.eqioerrortype lib.systemioerror.inst.showioerrortype lib.systemioerror.permissionerrortype lib.systemioerror.usererrortype N26
-- Report 2010 42: System.IO.Error's IOErrorType, its eight values with their Eq and Show, mkIOError, which makes
-- an error of a kind that the predicates tell (isAlreadyExistsError's only maker in 2010), and annotateIOError,
-- which puts its location in front of the error's text (tests/hs2010/readings.md's N26) and keeps the error's file
-- where it is given none. IOErrorType's Show is base 4.3's texts, where 42 gives none.
module Main (main) where

import System.IO
import System.IO.Error

main :: IO ()
main = do
  let e1 = mkIOError eofErrorType "myRead" (Just stdin) (Just "in.txt")
  print e1
  print (isEOFError e1, isDoesNotExistError e1, ioeGetFileName e1, fmap show (ioeGetHandle e1), ioeGetErrorString e1)
  let e2 = mkIOError userErrorType "my own" Nothing Nothing
  print (e2, isUserError e2, ioeGetErrorString e2, e2 == userError "my own")
  print [alreadyExistsErrorType, doesNotExistErrorType, alreadyInUseErrorType, fullErrorType, eofErrorType,
         illegalOperationErrorType, permissionErrorType, userErrorType]
  print (eofErrorType == eofErrorType, eofErrorType == fullErrorType, fullErrorType /= permissionErrorType)
  let kinds = [isAlreadyExistsError, isDoesNotExistError, isAlreadyInUseError, isFullError, isEOFError,
               isIllegalOperation, isPermissionError, isUserError]
      types = [alreadyExistsErrorType, doesNotExistErrorType, alreadyInUseErrorType, fullErrorType, eofErrorType,
               illegalOperationErrorType, permissionErrorType, userErrorType]
  print [[p (mkIOError t "here" Nothing Nothing) | p <- kinds] == [t == t' | t' <- types] | t <- types]
  r <- try (openFile "/nonexistent/file" ReadMode)
  case r of
    Left e -> do
      let e3 = annotateIOError e "loading the settings" Nothing Nothing
      print (isDoesNotExistError e3, ioeGetFileName e3)
      print e3
      let e4 = annotateIOError e "again" Nothing (Just "other")
      print (ioeGetFileName e4)
    Right _ -> putStrLn "opened?"
  r2 <- try (ioError (mkIOError permissionErrorType "x" Nothing (Just "f")))
  print (either isPermissionError (const False) r2)
