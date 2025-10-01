@echo off
setlocal enabledelayedexpansion

REM ====== EDIT THESE 3 IF NEEDED ======
set "WG=madhu-clickstream_wg"
set "DB=madhu_clickstream_db"
set "LAKE_BUCKET=madhu-clickstream-lake"
REM ====================================
set "OUT=s3://%LAKE_BUCKET%/athena-results/"

REM SQL can be passed as the 1st argument, otherwise default to a sample
if "%~1"=="" (
  set "SQL=SELECT * FROM fact_events LIMIT 5;"
) else (
  set "SQL=%~1"
)

echo Starting Athena query in workgroup [%WG%], db [%DB%]...
aws athena start-query-execution ^
  --work-group "%WG%" ^
  --query-execution-context Database="%DB%" ^
  --result-configuration OutputLocation="%OUT%" ^
  --query-string "%SQL%" ^
  --query "QueryExecutionId" --output text 1>"%TEMP%\qid.txt" 2>"%TEMP%\athena_start_err.txt"
if errorlevel 1 (
  echo StartQueryExecution FAILED:
  type "%TEMP%\athena_start_err.txt"
  exit /b 1
)

set /p QID=<"%TEMP%\qid.txt"
echo QID=%QID%

:poll
aws athena get-query-execution ^
  --query-execution-id "%QID%" ^
  --query "QueryExecution.Status.State" --output text 1>"%TEMP%\state.txt" 2>"%TEMP%\athena_poll_err.txt"
if errorlevel 1 (
  echo get-query-execution FAILED:
  type "%TEMP%\athena_poll_err.txt"
  exit /b 1
)

set /p STATE=<"%TEMP%\state.txt"
echo STATE=%STATE%

if /I "%STATE%"=="SUCCEEDED" goto show
if /I "%STATE%"=="FAILED"   goto failed
if /I "%STATE%"=="CANCELLED" goto failed

REM still running → wait and poll again
timeout /t 2 >nul
goto poll

:show
echo.
echo == RESULTS ==
aws athena get-query-results --query-execution-id "%QID%" --output table
exit /b 0

:failed
echo.
echo == FAILED: reason ==
aws athena get-query-execution ^
  --query-execution-id "%QID%" ^
  --query "QueryExecution.Status.StateChangeReason" --output text
exit /b 1
