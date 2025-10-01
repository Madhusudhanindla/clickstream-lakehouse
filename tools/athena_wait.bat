@echo off
setlocal enabledelayedexpansion

REM ==== EDIT IF NEEDED ====
set "WG=madhu-clickstream_wg"
set "DB=madhu_clickstream_db"
set "LAKE_BUCKET=madhu-clickstream-lake"
REM =========================
set "OUT=s3://%LAKE_BUCKET%/athena-results/"

REM Use arg as SQL if provided, else default
if "%~1"=="" (
  set "SQL=SELECT * FROM fact_events LIMIT 5;"
) else (
  set "SQL=%~1"
)

echo Starting query in WG=%WG%, DB=%DB%
for /f "tokens=* delims=" %%I in ('
  aws athena start-query-execution ^
    --work-group %WG% ^
    --query-execution-context Database^="%DB%" ^
    --result-configuration OutputLocation^=%OUT% ^
    --query-string "%%SQL%%" ^
    --query "QueryExecutionId" --output text
') do set "QID=%%I"
echo QID=%QID%

:poll
for /f "tokens=* delims=" %%S in ('
  aws athena get-query-execution --query-execution-id %QID% ^
    --query "QueryExecution.Status.State" --output text
') do set "STATE=%%S"
echo STATE=%STATE%

if /I "%STATE%"=="SUCCEEDED" goto show
if /I "%STATE%"=="FAILED"   goto failed
if /I "%STATE%"=="CANCELLED" goto failed

timeout /t 2 >nul
goto poll

:show
echo.
echo == RESULTS ==
aws athena get-query-results --query-execution-id %QID% --output table
exit /b 0

:failed
echo.
echo == FAILED: reason ==
aws athena get-query-execution ^
  --query-execution-id %QID% ^
  --query "QueryExecution.Status.StateChangeReason" --output text
exit /b 1
