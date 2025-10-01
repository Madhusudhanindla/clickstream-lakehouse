@echo off
setlocal enabledelayedexpansion

REM ===== EDIT THESE 3 IF NEEDED =====
set "WG=madhu-clickstream_wg"
set "LAKE_BUCKET=madhu-clickstream-lake"
set "DB=madhu_clickstream_db"
REM ===================================

set "OUT=s3://%LAKE_BUCKET%/athena-results/"
set "DB_LOC=s3://%LAKE_BUCKET%/athena-warehouse/%DB%/"
REM Fresh empty path so CTAS never collides
set "TBL_LOC=s3://%LAKE_BUCKET%/athena-warehouse/%DB%/fact_events_%RANDOM%/"

echo == Ensure schema exists ==
for /f "tokens=* delims=" %%I in ('
  aws athena start-query-execution ^
    --work-group %WG% ^
    --result-configuration OutputLocation^=%OUT% ^
    --query-string "CREATE DATABASE IF NOT EXISTS %DB% LOCATION '%DB_LOC%';" ^
    --query "QueryExecutionId" --output text
') do set "QID=%%I"
call :wait_or_fail

echo == Drop any old table ==
for /f "tokens=* delims=" %%I in ('
  aws athena start-query-execution ^
    --work-group %WG% ^
    --query-execution-context Database^="%DB%" ^
    --result-configuration OutputLocation^=%OUT% ^
    --query-string "DROP TABLE IF EXISTS fact_events;" ^
    --query "QueryExecutionId" --output text
') do set "QID=%%I"
call :wait_or_fail

echo == Create Iceberg table via CTAS (with 1 seed row) ==
set "SQL=CREATE TABLE fact_events WITH (table_type='ICEBERG',is_external=false,location='%TBL_LOC%',format='PARQUET',partitioning=ARRAY['event_date']) AS SELECT TIMESTAMP '2025-09-25 12:00:00' AS event_time,'u1' AS user_id,'s1' AS session_id,'app_open' AS event_name,MAP(ARRAY['source'],ARRAY['smoke']) AS props,DATE '2025-09-25' AS event_date;"
for /f "tokens=* delims=" %%I in ('
  aws athena start-query-execution ^
    --work-group %WG% ^
    --query-execution-context Database^="%DB%" ^
    --result-configuration OutputLocation^=%OUT% ^
    --query-string "%SQL%" ^
    --query "QueryExecutionId" --output text
') do set "QID=%%I"
call :wait_or_fail

echo == SHOW TABLES ==
for /f "tokens=* delims=" %%I in ('
  aws athena start-query-execution ^
    --work-group %WG% ^
    --query-execution-context Database^="%DB%" ^
    --result-configuration OutputLocation^=%OUT% ^
    --query-string "SHOW TABLES;" ^
    --query "QueryExecutionId" --output text
') do set "QID=%%I"
aws athena get-query-results --query-execution-id %QID% --output table

echo == SELECT sample rows ==
for /f "tokens=* delims=" %%I in ('
  aws athena start-query-execution ^
    --work-group %WG% ^
    --query-execution-context Database^="%DB%" ^
    --result-configuration OutputLocation^=%OUT% ^
    --query-string "SELECT * FROM fact_events LIMIT 5;" ^
    --query "QueryExecutionId" --output text
') do set "QID=%%I"
call :wait_or_fail
aws athena get-query-results --query-execution-id %QID% --output table

echo Done.
exit /b 0

:wait_or_fail
for /l %%n in (1,1,90) do (
  for /f "tokens=* delims=" %%S in ('
    aws athena get-query-execution --query-execution-id %QID% ^
      --query "QueryExecution.Status.State" --output text
  ') do set "STATE=%%S"
  if /I "!STATE!"=="SUCCEEDED" exit /b 0
  if /I "!STATE!"=="FAILED" (
    echo FAILED:
    aws athena get-query-execution --query-execution-id %QID% ^
      --query "QueryExecution.Status.StateChangeReason" --output text
    exit /b 1
  )
  if /I "!STATE!"=="CANCELLED" (
    echo CANCELLED
    exit /b 1
  )
  timeout /t 2 >nul
)
echo TIMEOUT waiting for Athena query %QID%
exit /b 1
